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

RSpec.describe Wecom::Client, :webmock do
  subject(:client) { described_class.new(connection, cache:) }

  let(:connection) { build(:wecom_connection) }
  let(:cache) { ActiveSupport::Cache::MemoryStore.new }
  let(:root) { described_class::API_ROOT }
  let!(:token_request) do
    stub_request(:get, "#{root}gettoken")
      .with(query: { corpid: "wwexample", corpsecret: "test-application-secret" })
      .to_return(body: { access_token: "token-one", expires_in: 7200 }.to_json)
  end

  it "caches tokens and reads only the requested department" do
    members = stub_request(:get, "#{root}user/list")
      .with(query: { access_token: "token-one", department_id: "2", fetch_child: "0" })
      .to_return(body: { errcode: 0, userlist: [] }.to_json)
    2.times { expect(client.members(2)).to eq([]) }
    expect(token_request).to have_been_requested.once
    expect(members).to have_been_requested.twice
  end

  it "refreshes an expired token once" do
    remove_request_stub(token_request)
    token_refresh = stub_request(:get, "#{root}gettoken")
      .with(query: { corpid: "wwexample", corpsecret: "test-application-secret" })
      .to_return(body: { access_token: "token-one", expires_in: 7200 }.to_json)
      .then.to_return(body: { access_token: "token-two", expires_in: 7200 }.to_json)
    stub_request(:get, "#{root}department/list").with(query: { access_token: "token-one" })
      .to_return(body: { errcode: 42001, errmsg: "expired" }.to_json)
    stub_request(:get, "#{root}department/list").with(query: { access_token: "token-two" })
      .to_return(body: { errcode: 0, department: [{ id: 1 }] }.to_json)
    expect(client.departments).to eq([{ "id" => 1 }])
    expect(token_refresh).to have_been_requested.twice
  end

  it "does not expose API error details or credentials" do
    stub_request(:get, "#{root}department/list").with(query: { access_token: "token-one" })
      .to_return(body: { errcode: 60011, errmsg: "secret details" }.to_json)
    expect { client.departments }.to raise_error(Wecom::Error, "WeCom API error 60011")
  end

  it "reports network failure without the request URL" do
    remove_request_stub(token_request)
    stub_request(:get, "#{root}gettoken")
      .with(query: { corpid: "wwexample", corpsecret: "test-application-secret" }).to_timeout
    expect { client.departments }.to raise_error(Wecom::Error, "WeCom connection failed")
  end
end
