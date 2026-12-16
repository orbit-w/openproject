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

RSpec.describe "WeCom administration", :skip_csrf, type: :rails_request do
  let(:admin) { create(:admin) }
  let(:directory_path) { wecom_connection_path(tab: :directory) }

  it "rejects non-administrators" do
    login_as(create(:user))
    get wecom_connection_path
    expect(response).to have_http_status(:forbidden)
    post synchronize_wecom_connection_path
    expect(response).to have_http_status(:forbidden)
    post test_connection_wecom_connection_path
    expect(response).to have_http_status(:forbidden)
    get wecom_test_login_path
    expect(response).to have_http_status(:forbidden)
    post wecom_test_login_path
    expect(response).to have_http_status(:forbidden)
  end

  it "renders configuration before the first save" do
    login_as(admin)
    get wecom_connection_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(Wecom::Connection.current.callback_url)
    expect(response.body).not_to include(wecom_test_login_path)
    get directory_path
    expect(response.parsed_body.at_css("form[action='#{wecom_connection_path}']")).to be_present
    expect(response.parsed_body.at_css("form[action='#{synchronize_wecom_connection_path}']")).to be_nil
    post test_connection_wecom_connection_path
    expect(response).to have_http_status(:not_found)
  end

  it "shows the site settings link instead of suggesting localhost for the WeCom domain" do
    connection = Wecom::Connection.new
    allow(Wecom::Connection).to receive(:current).and_return(connection)
    allow(connection).to receive(:callback_url).and_return("http://localhost:3000/wecom/callback")
    login_as(admin)
    get wecom_connection_path
    expect(response.parsed_body.at_css("a[href='#{admin_settings_general_path}']")).to be_present
    expect(response.body).to include(I18n.t("wecom.check.local_callback"))
  end

  it "saves configuration, never redisplays the secret, and preserves it on blank update" do
    login_as(admin)
    patch wecom_connection_path, params: {
      wecom_connection: { corp_id: "wwexample", agent_id: "1000002", wecom_secret: "secret-for-admin-test", login_enabled: true }
    }
    expect(response).to redirect_to(wecom_connection_path)
    expect(Wecom::Connection.current.wecom_secret).to eq("secret-for-admin-test")
    get wecom_connection_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("secret-for-admin-test")
    expect(response.parsed_body.at_css("a[href='#{directory_path}']")).to be_present
    expect(response.parsed_body.at_css("input[name='wecom_connection[login_enabled]'][checked]")).to be_present
    patch wecom_connection_path, params: { wecom_connection: { wecom_secret: "", sync_enabled: true } }
    expect(Wecom::Connection.current.wecom_secret).to eq("secret-for-admin-test")
  end

  it "queues a manual sync independently of the schedule switch" do
    create(:wecom_connection, sync_enabled: false, last_sync_error: "WeCom API error 60020")
    login_as(admin)
    expect { post synchronize_wecom_connection_path }.to have_enqueued_job(Wecom::SynchronizationJob).with(manual: true)
    expect(response).to redirect_to(directory_path)
    follow_redirect!
    expect(response.parsed_body.at_css("#content").text).to include(I18n.t("wecom.sync_started"))
    expect(response.parsed_body.at_css("#content").text).not_to include("60020", I18n.t("wecom.empty_directory_hint"))
  end

  it "keeps invalid settings in the form without exposing the submitted secret" do
    create(:wecom_connection)
    login_as(admin)
    patch wecom_connection_path, params: { wecom_connection: { agent_id: "bad-id", wecom_secret: "replacement-secret" } }

    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.at_css("input[name='wecom_connection[agent_id]']")["value"]).to eq("bad-id")
    expect(response.parsed_body.at_css("#content").text).to include("Application ID (AgentID) is invalid")
    expect(response.body).not_to include("replacement-secret")
  end

  it "shows errors for both missing credentials on the first save" do
    login_as(admin)
    patch wecom_connection_path, params: { wecom_connection: { agent_id: "1000002" } }
    expect(response).to have_http_status(:unprocessable_content)
    expect(response.parsed_body.at_css("#content").text)
      .to include("Corporation ID (CorpID) can't be blank", "Application secret can't be blank")
  end

  it "shows the last sync failure with one empty state only on the directory tab" do
    connection = create(:wecom_connection, last_sync_error: "WeCom API error 60020")
    login_as(admin)
    get wecom_connection_path
    expect(response.body).not_to include(connection.last_sync_error)

    get directory_path
    content = response.parsed_body.at_css("#content")
    expect(content.text).to include(I18n.t("wecom.sync_api_failed", code: 60020), I18n.t("wecom.empty_directory"))
    expect(content.at_css("[role='table']")).to be_nil
    expect(content.at_css("form[action='#{synchronize_wecom_connection_path}']")).to be_present
    expect(content.at_css("input[type='password']")).to be_nil
  end

  it "renders the synchronized directory and binding form" do
    connection = create(:wecom_connection)
    department = create(:wecom_department, connection:)
    member = create(:wecom_member, connection:, department:)
    login_as(admin)
    get directory_path
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.css("[role='table']").pluck("aria-label"))
      .to eq([I18n.t("wecom.departments"), I18n.t("wecom.members")])
    expect(response.body).to include(department.name, member.external_id, edit_wecom_member_path(member))
    get edit_wecom_member_path(member)
    expect(response).to have_http_status(:ok)
    expect(response.parsed_body.at_css("a[href='#{directory_path}']")).to be_present
  end

  it "shows an email reminder only for accounts using the WeCom placeholder" do
    connection = create(:wecom_connection, auto_create_users: true)
    member = create(:wecom_member, connection:, email: nil)
    Wecom::ProvisionUserService.provision_automatically(member)
    login_as(admin)
    get directory_path
    link = response.parsed_body.at_css("a[href='#{edit_user_path(member.user)}']")
    expect(link.text).to eq(I18n.t("wecom.add_email"))
    expect(response.body).to include(I18n.t("wecom.missing_email_hint"))
    expect(response.body).not_to include(member.placeholder_email)
    member.user.update!(mail: "real@example.com")
    get directory_path
    expect(response.body).not_to include(I18n.t("wecom.missing_email_hint"), I18n.t("wecom.add_email"))
  end

  it "keeps pagination on the directory tab", with_settings: { per_page_options: "1,20" } do
    connection = create(:wecom_connection)
    create(:wecom_member, name: "Alice", external_id: "alice", connection:)
    member = create(:wecom_member, name: "Bob", external_id: "bob", connection:, user: create(:user))
    login_as(admin)
    get directory_path

    next_page = response.parsed_body.at_css(".op-pagination--pages a[href*='page=2']")
    expect(next_page["href"]).to include("tab=directory")
    get next_page["href"]
    expect(response.body).to include(member.name, edit_user_path(member.user))
  end

  describe "testing the application", :webmock do
    let!(:connection) { create(:wecom_connection, login_enabled: false) }
    let(:root) { Wecom::Client::API_ROOT }

    before do
      login_as(admin)
      stub_request(:get, "#{root}gettoken")
        .with(query: { corpid: connection.corp_id, corpsecret: connection.wecom_secret })
        .to_return(body: { errcode: 0, access_token: "check-token", expires_in: 7200 }.to_json)
    end

    def check_application(response_body)
      stub_request(:get, "#{root}agent/get")
        .with(query: { access_token: "check-token", agentid: connection.agent_id })
        .to_return(body: response_body.to_json)
      post test_connection_wecom_connection_path
      expect(response).to redirect_to(wecom_connection_path)
    end

    it "tests the saved credentials independently of login and directory sync" do
      get wecom_connection_path
      expect(response.body).to include(wecom_test_login_path, test_connection_wecom_connection_path)
      expect { check_application(errcode: 0, agentid: connection.agent_id.to_i, close: 0) }
        .not_to change { connection.reload.attributes }
      expect(flash[:notice]).to eq(I18n.t("wecom.check.app_verified"))
    end

    it "distinguishes a different application from a disabled one" do
      check_application(errcode: 0, agentid: 1000003)
      expect(flash[:error]).to eq(I18n.t("wecom.check.wrong_agent"))
      check_application(errcode: 0, agentid: connection.agent_id.to_i, close: 1)
      expect(flash[:error]).to eq(I18n.t("wecom.check.app_disabled"))
    end

    it "reports only the numeric WeCom error, even when the provider includes credentials" do
      check_application(errcode: 60020, errmsg: connection.wecom_secret)
      expect(flash[:error]).to eq(I18n.t("wecom.check.api_failed", code: 60020))
      expect(flash[:error]).not_to include(connection.wecom_secret)
      follow_redirect!
      expect(response.parsed_body.at_css("#content").text).to include(I18n.t("wecom.check.api_failed", code: 60020))
      expect(response.parsed_body.at_css("#primerized-flash-messages").text).not_to include("60020")
    end

    it "rejects an invalid provider response without displaying its contents" do
      check_application(errcode: connection.wecom_secret)
      expect(flash[:error]).to eq(I18n.t("wecom.check.connection_failed"))
    end
  end
end
