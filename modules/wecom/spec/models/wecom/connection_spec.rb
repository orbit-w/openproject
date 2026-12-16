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

RSpec.describe Wecom::Connection do
  subject(:connection) { create(:wecom_connection) }

  it "stores an authenticated encrypted secret and preserves it on a blank update" do
    expect(connection.encrypted_secret).not_to include("test-application-secret")
    connection.update!(wecom_secret: "")
    expect(connection.reload.wecom_secret).to eq("test-application-secret")
  end

  it "rejects changing the corporation of existing identities" do
    expect(connection.update(corp_id: "another-corporation")).to be(false)
  end

  it "invalidates the credential fingerprint when credentials change" do
    expect { connection.update!(wecom_secret: "replacement") }.to change(connection, :credential_fingerprint)
  end

  it "recognizes loopback callback hosts" do
    %w[localhost dev.localhost 127.0.0.1 [::1]].each do |host|
      allow(ActionMailer::Base).to receive(:default_url_options).and_return({ host:, protocol: "http", port: 3000 })
      expect(connection).to be_local_callback
    end
  end

  it "separates the WeCom domain from the public callback URL including the path prefix" do
    allow(ActionMailer::Base).to receive(:default_url_options)
      .and_return({ host: "projects.example.org", protocol: "https", script_name: "/op" })
    expect(connection).not_to be_local_callback
    expect(connection.callback_host).to eq("projects.example.org")
    expect(connection.callback_url).to eq("https://projects.example.org/op/wecom/callback")
  end
end
