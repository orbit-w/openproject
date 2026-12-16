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

RSpec.describe "WeCom login", :skip_2fa_stage, :webmock, type: :rails_request do
  let!(:connection) { create(:wecom_connection) }
  let(:user) { create(:user, first_login: false) }
  let!(:member) { create(:wecom_member, connection:, user:) }
  let(:root) { Wecom::Client::API_ROOT }

  before do
    stub_request(:get, "#{root}gettoken").with(query: hash_including("corpid" => connection.corp_id))
      .to_return(body: { access_token: "login-token", expires_in: 7200 }.to_json)
    stub_request(:get, "#{root}auth/getuserinfo").with(query: { access_token: "login-token", code: "valid-code" })
      .to_return(body: { errcode: 0, userid: member.external_id }.to_json)
    stub_request(:get, "#{root}user/get").with(query: { access_token: "login-token", userid: member.external_id })
      .to_return(body: { errcode: 0, userid: member.external_id, status: 1 }.to_json)
  end

  def begin_login(path: wecom_login_path, headers: {})
    get path, params: { back_url: "/projects" }
    token = response.parsed_body.at_css("form[action='#{path}'] input[name=authenticity_token]")["value"]
    post path, params: { authenticity_token: token, back_url: "/projects" }, headers: headers
    expect(response).to have_http_status(:found)
    expect(session[:wecom_login]).to be_present, "Login did not start: #{response.status} #{response.location}"
    session[:wecom_login].with_indifferent_access.fetch(:state)
  end

  def callback(state)
    get wecom_callback_path, params: { state:, code: "valid-code" }
  end

  it "shows a WeCom entry without an enterprise token" do
    get signin_path
    expect(response.body).to include(wecom_login_path)
  end

  context "when the sign-in page uses a different address from the callback" do
    before do
      allow(ActionMailer::Base).to receive(:default_url_options)
        .and_return({ host: "127.0.0.1", port: 3000, protocol: "http" })
      host! "localhost:3000"
    end

    it "moves the browser to the configured host before starting the session" do
      get wecom_login_path, params: { back_url: "/projects", code: "unused", state: "unused" }
      expect(response).to have_http_status(:see_other)
      expect(response.location).to eq("http://127.0.0.1:3000/wecom/login?back_url=%2Fprojects")
      expect(session[:wecom_login]).to be_nil

      follow_redirect!
      expect(response).to have_http_status(:ok)
      token = response.parsed_body.at_css("form[action='#{wecom_login_path}'] input[name=authenticity_token]")["value"]
      post wecom_login_path, params: { authenticity_token: token, back_url: "/projects" }
      query = URI.decode_www_form(URI(response.location).query).to_h
      expect(query.fetch("redirect_uri")).to eq("http://127.0.0.1:3000/wecom/callback")
      callback(query.fetch("state"))
      expect(session[:user_id]).to eq(user.id)
      expect(response).to redirect_to("/projects")
    end

    it "restarts the handoff with a GET if a stale form is submitted on an alias", :skip_csrf do
      post wecom_login_path
      expect(response).to have_http_status(:see_other)
      expect(response.location).to eq("http://127.0.0.1:3000/wecom/login")
      expect(session[:wecom_login]).to be_nil
    end

    it "opens administrator verification on the callback origin without forwarding the session" do
      login_as(create(:admin))
      get wecom_test_login_path
      expect(response.location).to eq("http://127.0.0.1:3000/wecom/connection/test_login")
      expect(session[:wecom_login]).to be_nil
    end
  end

  it "starts desktop login with the configured callback URL and completes a core session" do
    state = begin_login
    uri = URI(response.location)
    expect(uri.host).to eq("login.work.weixin.qq.com")
    query = URI.decode_www_form(uri.query).to_h
    expect(query).to include("login_type" => "CorpApp", "redirect_uri" => connection.callback_url)
    callback(state)
    expect(response).to redirect_to("/projects")
    expect(session[:user_id]).to eq(user.id)
    expect(session[:wecom_login]).to be_nil
    expect(response.headers["Cache-Control"]).to include("no-store")
  end

  it "can provision a synchronized employee without email on first sign-in" do
    connection.update!(auto_create_users: true)
    member.update!(user: nil, email: nil)
    callback(begin_login)
    expect(member.reload.user).to be_present
    expect(session[:user_id]).to eq(member.user_id)
    expect(member.user.mail).to end_with("@noemail.invalid")
    expect(member.email).to be_nil
    expect(member.user).not_to be_admin
  end

  it "preserves the account and fills the placeholder from a verified sign-in profile" do
    connection.update!(auto_create_users: true)
    member.update!(user: nil, email: nil)
    Wecom::ProvisionUserService.provision_automatically(member)
    account = member.user
    profile = { errcode: 0, userid: member.external_id, status: 1, biz_mail: "real@example.com" }
    stub_request(:get, "#{root}user/get").with(query: { access_token: "login-token", userid: member.external_id })
      .to_return(body: profile.to_json)
    callback(begin_login)
    expect(session[:user_id]).to eq(account.id)
    expect(account.reload.mail).to eq("real@example.com")
    expect(member.reload.user).to eq(account)
  end

  it "uses in-client authorization inside WeCom" do
    begin_login(headers: { "HTTP_USER_AGENT" => "Mozilla/5.0 wxwork/4.1.0" })
    expect(response.location).to start_with("https://open.weixin.qq.com/connect/oauth2/authorize?")
    expect(response.location).to include("scope=snsapi_base")
  end

  it "rejects starting authentication without a CSRF token" do
    post wecom_login_path
    expect(session[:wecom_login]).to be_nil
    expect(response).to have_http_status(:unprocessable_content)
  end

  it "rejects API formats even when core CSRF handling treats them specially" do
    post wecom_login_path(format: :json)
    expect(session[:wecom_login]).to be_nil
    expect(response).to have_http_status(:not_acceptable)
  end

  it "rejects callbacks without a matching session and never queries WeCom" do
    callback("forged")
    expect(response).to redirect_to(signin_path)
    expect(flash[:error]).to eq(I18n.t("wecom.errors.session_missing"))
    expect(session[:user_id]).to be_nil
    expect(WebMock).not_to have_requested(:get, "#{root}auth/getuserinfo").with(query: hash_including(code: "valid-code"))
  end

  it "rejects a mismatched state and consumes the pending request" do
    begin_login
    callback("wrong")
    expect(session[:user_id]).to be_nil
    expect(session[:wecom_login]).to be_nil
  end

  it "requires the original browser even with the correct state and authorization code" do
    state = begin_login
    other = ActionDispatch::Integration::Session.new(Rails.application)
    other.host! Setting.host_name
    other.get wecom_callback_path, params: { state:, code: "valid-code" }
    expect(other.request.session[:user_id]).to be_nil
    expect(WebMock).not_to have_requested(:get, "#{root}auth/getuserinfo").with(query: hash_including(code: "valid-code"))

    callback(state)
    expect(session[:user_id]).to eq(user.id)
  end

  it "rejects expired state" do
    state = begin_login
    travel 6.minutes do
      callback(state)
      expect(session[:user_id]).to be_nil
      expect(response).to redirect_to(signin_path)
    end
  end

  it "does not exchange a code again when the callback is replayed" do
    state = begin_login
    2.times { callback(state) }
    expect(WebMock).to have_requested(:get, "#{root}auth/getuserinfo")
      .with(query: { access_token: "login-token", code: "valid-code" }).once
  end

  it "rejects an old authorization after credentials change" do
    state = begin_login
    connection.update!(agent_id: "1000003")
    callback(state)
    expect(session[:user_id]).to be_nil
  end

  it "does not follow an external back URL after successful authentication" do
    get wecom_login_path
    token = response.parsed_body.at_css("form[action='#{wecom_login_path}'] input[name=authenticity_token]")["value"]
    post wecom_login_path, params: { authenticity_token: token, back_url: "https://untrusted.example/" }
    callback(session[:wecom_login].with_indifferent_access.fetch(:state))
    expect(session[:user_id]).to eq(user.id)
    expect(URI(response.location).host).not_to eq("untrusted.example")
  end

  it "rejects a missing authorization code" do
    state = begin_login
    get wecom_callback_path, params: { state: }
    expect(session[:user_id]).to be_nil
    expect(response).to redirect_to(signin_path)
  end

  it "rejects an OpenID for an external contact" do
    stub_request(:get, "#{root}auth/getuserinfo").with(query: { access_token: "login-token", code: "valid-code" })
      .to_return(body: { errcode: 0, openid: "external-contact" }.to_json)
    callback(begin_login)
    expect(session[:user_id]).to be_nil
  end

  it "checks live member status even when the directory still says active" do
    stub_request(:get, "#{root}user/get").with(query: { access_token: "login-token", userid: member.external_id })
      .to_return(body: { errcode: 0, userid: member.external_id, status: 2 }.to_json)
    callback(begin_login)
    expect(session[:user_id]).to be_nil
  end

  it "does not unlock or sign in a locked OpenProject user" do
    user.locked!
    callback(begin_login)
    expect(session[:user_id]).to be_nil
    expect(user.reload).to be_locked
  end

  it "refuses members outside the synchronized scope" do
    member.update!(in_scope: false)
    callback(begin_login)
    expect(session[:user_id]).to be_nil
  end

  it "runs the normal authentication stages before establishing a session" do
    OpenProject::Authentication::Stage.register :wecom_test_stage, "/login/wecom_test_stage"
    callback(begin_login)
    expect(response).to redirect_to("/login/wecom_test_stage")
    expect(session[:authenticated_user_id]).to eq(user.id)
    expect(session[:user_id]).to be_nil
  ensure
    OpenProject::Authentication::Stage.deregister :wecom_test_stage
  end

  it "hides and disables login when the administrator switches it off" do
    connection.update!(login_enabled: false)
    get signin_path
    expect(response.body).not_to include(wecom_login_path)
    get wecom_login_path
    expect(response).to have_http_status(:not_found)
  end

  it "allows the WeCom origins only on the login handoff page" do
    get signin_path
    expect(response.headers["Content-Security-Policy"]).not_to include("https://login.work.weixin.qq.com")
    get wecom_login_path
    expect(response.headers["Content-Security-Policy"]).to include("https://login.work.weixin.qq.com")
  end

  describe "administrator identity verification" do
    let(:admin) { create(:admin) }

    before do
      connection.update!(login_enabled: false, auto_create_users: true)
    end

    it "checks the configured callback without switching accounts or opening employee login" do
      get signin_path
      token = response.parsed_body.at_css("meta[name=csrf-token]")["content"]
      post signin_path, params: { username: admin.login, password: "adminADMIN!", authenticity_token: token }
      expect(session[:user_id]).to eq(admin.id)
      state = begin_login(path: wecom_test_login_path)
      expect(URI.decode_www_form(URI(response.location).query).to_h).to include("redirect_uri" => connection.callback_url)
      callback(state)
      expect(response).to redirect_to(wecom_connection_path)
      expect(flash[:notice]).to eq(I18n.t("wecom.check.identity_verified"))
      expect(session[:user_id]).to eq(admin.id)
      expect(session[:authenticated_user_id]).to be_nil
      expect(session[:wecom_login]).to be_nil
      expect(connection.reload).not_to be_login_enabled
      callback(state)
      expect(WebMock).to have_requested(:get, "#{root}auth/getuserinfo").with(query: hash_including(code: "valid-code")).once
    end

    it "never provisions an unbound member during the in-client check" do
      login_as(admin)
      member.update!(user: nil)
      state = begin_login(path: wecom_test_login_path, headers: { "HTTP_USER_AGENT" => "wxwork/4.1.0" })
      expect(URI(response.location).host).to eq("open.weixin.qq.com")
      expect { callback(state) }.not_to change(User, :count)
      expect(member.reload.user_id).to be_nil
      expect(flash[:notice]).to eq(I18n.t("wecom.check.binding_required"))
    end

    it "can confirm an employee identity before the first directory sync" do
      login_as(admin)
      member.destroy!
      expect { callback(begin_login(path: wecom_test_login_path)) }.not_to change(Wecom::Member, :count)
      expect(flash[:notice]).to eq(I18n.t("wecom.check.sync_required"))
    end

    it "requires the administrator who initiated the check" do
      login_as(admin)
      state = begin_login(path: wecom_test_login_path)
      login_as(create(:admin))
      callback(state)
      expect(response).to have_http_status(:forbidden)
      expect(session[:wecom_login]).to be_nil
      expect(WebMock).not_to have_requested(:get, "#{root}gettoken").with(query: hash_including(corpid: connection.corp_id))
    end

    it "rejects an invalid state without exchanging the code" do
      login_as(admin)
      begin_login(path: wecom_test_login_path)
      callback("wrong")
      expect(response).to redirect_to(wecom_connection_path)
      expect(flash[:error]).to eq(I18n.t("wecom.errors.invalid_state"))
      expect(WebMock).not_to have_requested(:get, "#{root}auth/getuserinfo").with(query: hash_including(code: "valid-code"))
    end

    it "requires a CSRF token" do
      login_as(admin)
      post wecom_test_login_path
      expect(response).to have_http_status(:unprocessable_content)
      expect(session[:wecom_login]).to be_nil
    end
  end
end
