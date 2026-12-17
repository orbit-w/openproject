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

RSpec.describe "Homescreen", "index" do
  let(:admin) { create(:admin) }
  let(:user) { build_stubbed(:user) }
  let!(:project) { create(:public_project) }
  let(:general_settings_page) { Pages::Admin::SystemSettings::General.new }
  let(:global_html_title) { Components::HtmlTitle.new }

  it "is reachable by the global menu" do
    login_as user
    visit root_url

    within "#main-menu" do
      click_on "Home"
    end

    expect(page).to have_current_path(home_path)
  end

  it "omits the My meetings and News widgets for signed-in users" do
    login_as user
    visit home_path

    within ".widget-boxes" do
      expect(page).to have_css("#grids-widgets-favorite-projects-box")
      expect(page).to have_no_css("#meetings-widgets-meetings-box", visible: :all)
      expect(page).to have_no_css("#grids-widgets-news-box", visible: :all)
    end
  end

  context "with a dynamic URL in the welcome text" do
    before do
      Setting.welcome_text = "With [a link to the public project]({{opSetting:base_url}}/projects/#{project.identifier})"
      Setting.welcome_on_homescreen = true
    end

    it "renders the correct link" do
      login_as user
      visit root_url
      expect(page)
        .to have_css("a[href=\"#{Rails.application.root_url}/projects/#{project.identifier}\"]")

      click_link "a link to the public project"
      expect(page).to have_current_path project_path(project)
    end

    it "can change the welcome text and still have a valid link", :js do
      login_as admin

      general_settings_page.visit!

      welcome_text_editor = general_settings_page.welcome_text_editor
      scroll_to_element(welcome_text_editor.container)
      welcome_text_editor.click_and_type_slowly("Hello! ")

      general_settings_page.press_save_button
      expect_and_dismiss_flash(message: "Successful update.")

      visit root_url
      expect(page)
        .to have_css("a[href=\"#{Rails.application.root_url}/projects/#{project.identifier}\"]")

      click_link "a link to the public project"
      expect(page).to have_current_path /#{Regexp.escape(project_path(project))}\/?$/
    end
  end

  describe "New features teaser", :js, with_config: { ee_hide_sidebar_upsells: false } do
    let(:release) { WhatsNew::Release.new(major: 18, minor: 0) }
    let(:feature) do
      WhatsNew::Release::Item.new(key: "line_0", title: "Type variants",
                                  description: "Use with shared workflows", url: "https://example.com/type-variants")
    end

    before do
      allow(WhatsNew::Release).to receive(:current).and_return(release)
      allow(release).to receive(:features).and_return([feature])
    end

    it "lists the features without links" do
      login_as user
      visit home_path

      within(".op-new-features") do
        expect(page).to have_css("li", text: "Type variants: Use with shared workflows")
        expect(page).to have_no_link("Type variants")
      end
    end
  end

  describe "Enterprise plans" do
    it "omits the promotion and trial link for community administrators" do
      login_as admin
      visit home_path

      within ".widget-boxes" do
        expect(page).to have_no_css("#homescreen-blocks-upsell-box", visible: :all)
        expect(page).to have_no_text(I18n.t("ee.upsell.plans_title"))
        expect(page).to have_no_link(href: trial_dialog_enterprise_trial_path)
      end
    end

    it "omits the promotion during a trial", :with_ee_trial do
      login_as user
      visit home_path

      within ".widget-boxes" do
        expect(page).to have_no_css("#homescreen-blocks-upsell-box", visible: :all)
      end
    end
  end

  describe "Community widget", with_config: { show_community_links: true } do
    it "omits both promotional widgets" do
      login_as user
      visit home_path

      within ".widget-boxes" do
        expect(page).to have_no_css("#homescreen-blocks-new-features-box", visible: :all)
        expect(page).to have_no_css("#homescreen-blocks-community-box", visible: :all)
      end
    end

    it "also omits the widget for Enterprise administrators" do
      allow(EnterpriseToken).to receive(:active?).and_return(true)
      login_as admin
      visit home_path

      within ".widget-boxes" do
        expect(page).to have_no_css("#homescreen-blocks-community-box", visible: :all)
      end
    end
  end

  describe "Homescreen links" do
    before do
      OpenProject::Static::Links.reset_cache
      login_as user
      visit root_url
    end

    after do
      OpenProject::Static::Links.reset_cache
    end

    context "when impressum_link is set",
            with_config: { impressum_link: "https://example.com/impressum/" } do
      it "shows only the configured legal notice" do
        within ".homescreen--links" do
          expect(page).to have_css("a", count: 1, visible: :all)
          expect(page).to have_link(I18n.t("homescreen.links.impressum"), href: "https://example.com/impressum/")
        end
      end
    end

    context "when impressum_link is not set",
            with_config: { impressum_link: nil } do
      it "omits the entire link row" do
        expect(page).to have_css(".widget-boxes")
        expect(page).to have_no_css(".homescreen--links", visible: :all)
      end
    end
  end
end
