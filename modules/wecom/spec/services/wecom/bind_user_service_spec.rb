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

RSpec.describe Wecom::BindUserService do
  let(:connection) { create(:wecom_connection) }
  let(:department) { create(:wecom_department, connection:) }
  let(:member) { create(:wecom_member, connection:, department:) }
  let(:admin) { create(:admin) }
  let(:user) { create(:user) }

  it "requires an administrator" do
    result = described_class.new(member, current_user: user).call(user_id: user.id)
    expect(result).not_to be_success
    expect(member.reload.user_id).to be_nil
  end

  it "binds the selected existing user and preserves their password" do
    password = user.current_password
    result = described_class.new(member, current_user: admin).call(user_id: user.id)
    expect(result).to be_success
    expect(member.reload.user).to eq(user)
    expect(user.reload.current_password).to eq(password)
    expect(user.department).to eq(department.group)
    expect(member).not_to be_provisioned
  end

  it "does not create an account on a blank manual binding form even when auto-creation is enabled" do
    connection.update!(auto_create_users: true)
    result = described_class.new(member, current_user: admin).call(email: " ")
    expect(result).not_to be_success
    expect(member.reload.user).to be_nil
    expect(member.email).to eq("zhangsan@example.com")
  end

  it "creates a new account using a real email supplied by the administrator" do
    result = described_class.new(member, current_user: admin).call(email: "new@example.com")
    expect(result).to be_success
    expect(member.reload.user.mail).to eq("new@example.com")
    expect(member).to be_provisioned
  end

  it "rolls back binding instead of taking a user from a manually managed department" do
    existing = create(:department)
    Groups::UpdateService.new(user: admin, model: existing).call(add_user_ids: [user.id])
    result = described_class.new(member, current_user: admin).call(user_id: user.id)
    expect(result).not_to be_success
    expect(member.reload.user).to be_nil
    expect(user.reload.user_auth_provider_links).to be_empty
    expect(user.department).to eq(existing)
  end

  it "does not rebind an already bound identity" do
    member.update!(user:)
    expect(described_class.new(member, current_user: admin).call(user_id: admin.id)).not_to be_success
    expect(member.reload.user).to eq(user)
  end
end
