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
# along with this program; if not, write to the Free Software
# Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA  02110-1301, USA.
#
# See COPYRIGHT and LICENSE files for more details.
#++

require "spec_helper"

RSpec.describe "Top menu and login page",
               type: :rails_request do
  def search_placeholder
    JSON.parse(response.parsed_body.at_css("opce-global-search")["data-placeholder"])
  end

  it "shows the logo without a badge by default in development" do
    allow(Rails.env).to receive(:development?).and_return(true)
    get "/login"

    header = response.parsed_body.at_css("header.op-app-header")
    expect(header.at_css(".op-logo--link")).to be_present
    expect(header.at_css(".op-app-header--environment")).to be_nil
  end

  context "with development highlighting enabled", with_config: { development_highlight_enabled: true } do
    it "marks both header layouts once" do
      login_as create(:admin)

      ["/", "/external_redirect?url=https://example.org"].each do |path|
        get path

        expect(response.parsed_body.css("header .op-app-header--environment").map(&:text))
          .to eq([I18n.t("header.development_badge")])
      end
    end
  end

  it "labels quick creation even when only its icon fits" do
    login_as create(:admin)
    get "/"

    button = response.parsed_body.at_css("#op-app-header--quick-add-menu-button")
    expect(button["aria-label"]).to eq(I18n.t(:button_create))
    expect(button.at_css(".Button-label").text).to eq(I18n.t(:button_create))
  end

  it "omits the environment badge without highlighting and respects disabled shortcuts",
     with_config: { development_highlight_enabled: false } do
    login_as create(:user, preferences: { disable_keyboard_shortcuts: true })

    get "/"

    expect(response.parsed_body.at_css(".op-app-header--environment")).to be_nil
    expect(response.parsed_body.at_css("opce-global-search")["data-show-shortcut"]).to eq("false")
  end

  context "when the help menu is hidden", with_config: { hidden_menu_items: { top_menu: %w[help] } } do
    it "omits the help button and dropdown from the login page" do
      get "/login"

      expect(response).to have_http_status(:ok)
      expect(response.parsed_body.at_css("[data-test-selector='header-help-button'], #op-app-header--help-menu-list")).to be_nil
    end

    it "keeps search and the user menu available after login" do
      login_as create(:user)
      get "/"

      html = response.parsed_body
      expect(html.at_css("[data-test-selector='header-help-button']")).to be_nil
      expect(html.at_css("opce-global-search")["data-show-shortcut"]).to eq("true")
      expect(html.at_css("[data-test-selector='op-app-header--user-menu-button']")).to be_present
    end
  end

  context "when login is required", with_settings: { login_required: true } do
    it "hides search but keeps the default help button for anonymous users" do
      get "/login"

      expect(response.body).not_to include("opce-global-search")
      expect(response.parsed_body.at_css("[data-test-selector='header-help-button']")).to be_present
    end

    it "shows the Chinese brand name for a logged-in Chinese user" do
      login_as create(:user, language: "zh-CN")

      get "/"

      expect(search_placeholder).to eq(I18n.t("global_search.placeholder", locale: :"zh-CN", app_title: "跃动方糖"))
    end
  end

  context "when login is not required", with_settings: { login_required: false } do
    it "uses the Chinese brand name for anonymous users" do
      get "/login", headers: { "Accept-Language" => "zh-CN" }

      expect(search_placeholder).to eq(I18n.t("global_search.placeholder", locale: :"zh-CN", app_title: "跃动方糖"))
    end

    it "retains the site title in English" do
      get "/login", headers: { "Accept-Language" => "en" }

      expect(search_placeholder).to eq(I18n.t("global_search.placeholder", locale: :en, app_title: Setting.app_title))
    end

    it "uses the configured title throughout the Chinese login page",
       with_settings: { login_required: false, app_title: "Acme Projects" } do
      get "/login", headers: { "Accept-Language" => "zh-CN" }

      html = response.parsed_body
      title = Setting.app_title
      expect(html.at_css("title").text).to end_with(" | #{title}")
      expect(html.at_css("meta[name='app_title']")["content"]).to eq(html.at_css("title").text)
      expect(html.at_css("#login-form h1").text.strip).to eq(I18n.t("account.login_title", locale: :"zh-CN", app_title: title))
      expect(html.at_css("noscript").text).to include(title)
      expect(search_placeholder).to eq(I18n.t("global_search.placeholder", locale: :"zh-CN", app_title: title))
    end
  end
end
