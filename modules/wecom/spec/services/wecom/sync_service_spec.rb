# frozen_string_literal: true

#-- copyright
# OpenProject is an open source project management software.
# Copyright (C) the OpenProject GmbH
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License version 3.
#
# OpenProject is a fork of ChiliProject, which is a fork of Redmine. The copyright follows:
# Copyright (C) 2006-2013 Jean-Philippe Lang
# Copyright (C) 2010-2013 the ChiliProject Team
#
# This program is free software; you can redistribute it and/or
# modify it under the terms of the GNU General Public License
# as published by the Free Software Foundation; either version 2
# of the License, or (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program. If not, see <https://www.gnu.org/licenses/>.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe Wecom::SyncService do
  subject(:synchronize) { described_class.new(connection, client:).call }

  let(:connection) { create(:wecom_connection, auto_create_users: true) }
  let(:client) { instance_double(Wecom::Client) }
  let(:departments) do
    [{ "id" => 2, "name" => "Engineering", "parentid" => 1 },
     { "id" => 1, "name" => "Company", "parentid" => 0 }]
  end
  let(:employee) do
    { "userid" => "zhangsan", "name" => "Zhang San", "email" => "zhangsan@example.com",
      "status" => 1, "department" => [1, 2], "main_department" => 2 }
  end

  before do
    allow(client).to receive(:departments).and_return(departments)
    allow(client).to receive(:members).with(1).and_return([employee])
    allow(client).to receive(:members).with(2).and_return([employee])
  end

  it "creates a hierarchy and one passwordless account in the primary department, idempotently" do
    expect(synchronize).to be_success
    member = connection.members.find_by!(external_id: "zhangsan")
    expect(member.user).to be_active
    expect(member.user.admin?).to be(false)
    expect(member.user.current_password).to be_nil
    expect(member.user.department.name).to eq("Engineering")
    expect(member.user.department.parent.name).to eq("Company")
    expect(member.user.department).to be_ldap_managed
    expect(member.user.user_auth_provider_links.first.external_id).to eq("zhangsan")
    expect { described_class.new(connection, client:).call }
      .not_to change(User, :count)
    expect(connection.departments.count).to eq(2)
  end

  it "retains stable department and user identities across renames and moves" do
    expect(synchronize).to be_success
    member = connection.members.first
    original_user = member.user_id
    engineering = connection.departments.find_by!(external_id: 2).group_id
    departments.first["name"] = "Development"
    employee["main_department"] = 1
    expect(described_class.new(connection, client:).call).to be_success
    expect(connection.departments.find_by!(external_id: 2).group_id).to eq(engineering)
    expect(member.reload.user_id).to eq(original_user)
    expect(member.user.department.name).to eq("Company")
  end

  context "when WeCom omits the email" do
    before { employee.delete("email") }

    it "creates one passwordless account per identity, leaving the directory email empty" do
      second = employee.merge("userid" => "other", "email" => " ")
      allow(client).to receive(:members).with(2).and_return([employee, second])
      expect(synchronize).to be_success
      members = connection.members.order(:id)
      expect(members.size).to eq(2)
      expect(members.map { |m| m.user.mail }.uniq.size).to eq(2)
      members.each do |member|
        expect(member).to be_provisioned
        expect(member.email).to be_nil
        expect(member.provisioning_error).to be_nil
        expect(member.user.mail).to match(/\Awecom_[a-f0-9]{32}@noemail\.invalid\z/)
        expect(member.user).to be_active
        expect(member.user).not_to be_admin
        expect(member.user.current_password).to be_nil
        expect(member.user.department).to eq(member.department.group)
        expect(member.user.user_auth_provider_links.first.external_id).to eq(member.external_id)
      end
      previous = members.map { |m| [m.user_id, m.user.mail] }
      expect { expect(described_class.new(connection, client:).call).to be_success }.not_to change(User, :count)
      expect(members.reload.map { |m| [m.user_id, m.user.mail] }).to eq(previous)
    end

    it "updates only its own placeholder when a real address becomes available" do
      expect(synchronize).to be_success
      member = connection.members.first
      user = member.user
      employee["biz_mail"] = "work@example.com"
      employee["email"] = "private@example.com"
      expect(described_class.new(connection, client:).call).to be_success
      expect(user.reload.mail).to eq("work@example.com")
      expect(member.reload.user).to eq(user)
      employee["biz_mail"] = "changed@example.com"
      expect(described_class.new(connection, client:).call).to be_success
      expect(user.reload.mail).to eq("work@example.com")
    end

    it "keeps a manually corrected address" do
      expect(synchronize).to be_success
      user = connection.members.first.user
      user.update!(mail: "corrected@example.com")
      employee["email"] = "later@example.com"
      expect(described_class.new(connection, client:).call).to be_success
      expect(user.reload.mail).to eq("corrected@example.com")
    end

    it "leaves an administrator's placeholder for manual correction" do
      expect(synchronize).to be_success
      member = connection.members.first
      user = member.user
      user.update!(admin: true)
      employee["email"] = "later@example.com"
      expect(described_class.new(connection, client:).call).to be_success
      expect(user.reload.mail).to eq(member.placeholder_email)
      expect(member.reload.provisioning_error).to eq(I18n.t("wecom.errors.email_manual_update"))
    end

    it "leaves a locked account and its placeholder unchanged" do
      expect(synchronize).to be_success
      member = connection.members.first
      user = member.user
      user.locked!
      employee["email"] = "later@example.com"
      expect(described_class.new(connection, client:).call).to be_success
      expect(user.reload).to be_locked
      expect(user.mail).to eq(member.placeholder_email)
      expect(member.reload.provisioning_error).to eq(I18n.t("wecom.errors.email_manual_update"))
    end

    it "keeps the original binding if the new email belongs to another user" do
      expect(synchronize).to be_success
      member = connection.members.first
      user = member.user
      existing = create(:user)
      employee["email"] = existing.mail
      expect(described_class.new(connection, client:).call).to be_success
      expect(member.reload.user).to eq(user)
      expect(member.provisioning_error).to be_present
      expect(user.reload.mail).to end_with("@noemail.invalid")
      expect(existing.reload.user_auth_provider_links).to be_empty
      employee["email"] = "free@example.com"
      expect(described_class.new(connection, client:).call).to be_success
      expect(user.reload.mail).to eq("free@example.com")
      expect(member.reload.provisioning_error).to be_nil
    end

    it "does not bind a pre-existing account that uses the placeholder address" do
      member = build(:wecom_member, connection:, external_id: employee.fetch("userid"))
      existing = create(:user, mail: member.placeholder_email)
      expect(synchronize).to be_success
      expect(connection.members.first.user_id).to be_nil
      expect(connection.members.first.provisioning_error).to be_present
      expect(existing.reload.user_auth_provider_links).to be_empty
    end

    it "does not create accounts when disabled or when the employee is inactive" do
      connection.update!(auto_create_users: false)
      expect(synchronize).to be_success
      expect(connection.members.first.user).to be_nil
      employee["status"] = 2
      connection.update!(auto_create_users: true)
      expect(described_class.new(connection, client:).call).to be_success
      expect(connection.members.first.user).to be_nil
    end
  end

  it "never automatically links an existing account by email" do
    existing = create(:user, mail: employee["email"])
    expect(synchronize).to be_success
    expect(connection.members.first.user).to be_nil
    expect(existing.reload.user_auth_provider_links).to be_empty
  end

  it "leaves the entire directory unchanged if a later API call fails" do
    expect(synchronize).to be_success
    original_time = connection.reload.last_synced_at
    departments.first["name"] = "Changed"
    allow(client).to receive(:members).with(1).and_raise(Wecom::Error, "WeCom API error 60011")
    expect(described_class.new(connection, client:).call).not_to be_success
    expect(connection.departments.find_by!(external_id: 2).group.name).to eq("Engineering")
    expect(connection.reload.last_synced_at).to eq(original_time)
    expect(connection.last_sync_error).to include("60011")
  end

  it "rejects cyclic or incomplete snapshots without creating data" do
    departments.last["parentid"] = 2
    expect(synchronize).not_to be_success
    expect(connection.departments).to be_empty
  end

  it "rolls back already applied department changes when a later model validation fails" do
    expect(synchronize).to be_success
    departments.last["name"] = "Renamed company"
    departments.first["name"] = "x" * 257
    expect(described_class.new(connection, client:).call).not_to be_success
    expect(connection.departments.find_by!(external_id: 1).group.name).to eq("Company")
    expect(connection.departments.find_by!(external_id: 2).group.name).to eq("Engineering")
  end

  it "rejects a truncated member response rather than removing absent people" do
    expect(synchronize).to be_success
    employee.delete("department")
    expect(described_class.new(connection, client:).call).not_to be_success
    expect(connection.members.first).to be_available
    expect(connection.members.first.user).to be_active
  end

  it "marks missing members unavailable, removes their department and locks provisioned accounts" do
    expect(synchronize).to be_success
    member = connection.members.first
    allow(client).to receive(:members).and_return([])
    allow(Sessions::DropAllSessionsService).to receive(:call!).and_call_original
    expect(described_class.new(connection, client:).call).to be_success
    expect(Sessions::DropAllSessionsService).to have_received(:call!).with(member.user)
    expect(member.reload).not_to be_available
    expect(member.user.reload).to be_locked
    expect(member.user.department).to be_nil
    expect(connection.departments.count).to eq(2)
  end

  it "does not unlock an account when the employee returns" do
    expect(synchronize).to be_success
    user = connection.members.first.user
    user.locked!
    expect(described_class.new(connection, client:).call).to be_success
    expect(user.reload).to be_locked
  end

  it "does not lock a pre-existing explicitly bound account" do
    connection.update!(auto_create_users: false)
    expect(synchronize).to be_success
    member = connection.members.first
    user = create(:user)
    member.update!(user:)
    employee["status"] = 2
    expect(described_class.new(connection, client:).call).to be_success
    expect(user.reload).to be_active
    expect(member.reload).not_to be_available
  end
end
