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

RSpec.describe "Sidebar and modules menu visibility", type: :rails_request do
  shared_let(:project) do
    create(:project,
           enabled_module_names: %w[work_package_tracking resource_management team_planner_view meetings news costs wiki])
  end
  shared_let(:admin) { create(:admin) }
  let(:sidebar) { page.find_by_id("main-menu") }
  let(:drawer_paths) { response.parsed_body.css("#op-app-header--modules-menu-list a").pluck("href") }
  let(:enterprise_paths) { [portfolios_path, resource_planners_path, team_planners_path] }
  let(:module_paths) { [meetings_path, news_index_path, reporting_cost_reports_path] }

  before { login_as admin }

  it "hides unavailable modules in the global sidebar and the modules menu" do
    get home_path

    expect(sidebar).to have_css("[data-name='work_packages']")
    expect(sidebar).to have_no_css("[data-name='portfolios'], [data-name='resource_management'], [data-name='team_planners']")
    expect(drawer_paths & enterprise_paths).to be_empty
    expect(drawer_paths).to include(*module_paths)
  end

  it "applies both global and top menu exclusions to the drawer when creating a work package",
     with_config: { hidden_menu_items: { global_menu: %w[meetings news cost_reports_global], top_menu: %w[projects] } } do
    get new_project_work_packages_path(project)

    expect(drawer_paths).to include(work_packages_path, my_time_path, wiki_pages_path)
    expect(drawer_paths & (enterprise_paths + module_paths + [projects_path])).to be_empty
  end

  it "omits the drawer button if the last available item is hidden",
     with_config: { hidden_menu_items: { global_menu: %w[home] } },
     with_settings: { login_required: true } do
    login_as User.anonymous
    get signin_path

    expect(response).to have_http_status(:ok)
    expect(page).to have_no_css("[data-test-selector='op-app-header--modules-menu-button']", visible: :all)
  end

  it "hides unavailable modules in a project" do
    get project_work_packages_path(project)

    expect(sidebar).to have_css("[data-name='work_packages']")
    expect(sidebar).to have_no_css("[data-name='resource_management'], [data-name='team_planner_view']")
  end

  it "keeps licensed modules visible", with_ee: %i[portfolio_management resource_management team_planner_view] do
    get home_path

    expect(sidebar).to have_css("[data-name='portfolios']")
    expect(sidebar).to have_css("[data-name='resource_management']")
    expect(sidebar).to have_css("[data-name='team_planners']")
    expect(drawer_paths).to include(*enterprise_paths)
  end

  it "omits upsell links in grouped submenu items" do
    get work_packages_menu_path

    expect(page).to have_link(I18n.t("js.work_packages.default_queries.all_open"))
    expect(page).to have_no_link(I18n.t("js.work_packages.default_queries.shared_with_me"))
    expect(page).to have_no_link(I18n.t("js.work_packages.default_queries.shared_with_users"))
  end

  it "keeps the sharing filters when licensed", with_ee: %i[work_package_sharing] do
    get work_packages_menu_path

    expect(page).to have_link(I18n.t("js.work_packages.default_queries.shared_with_me"))
    expect(page).to have_link(I18n.t("js.work_packages.default_queries.shared_with_users"))
  end

  it "omits upsell links in ungrouped submenu items" do
    get menu_project_meetings_path(project)

    expect(page).to have_link(I18n.t(:label_all_meetings))
    expect(page).to have_no_link(I18n.t(:label_meeting_templates))
  end

  it "omits the sharing upsell in the notifications sidebar" do
    get notifications_menu_path

    expect(page).to have_link(I18n.t("notifications.menu.inbox"))
    expect(page).to have_no_link(I18n.t("notifications.reasons.shared"))
  end

  context "with sidebar upsells enabled", with_config: { ee_hide_sidebar_upsells: false } do
    it "restores unavailable modules with their Enterprise icons" do
      get home_path

      expect(sidebar).to have_css("[data-name='portfolios'] .upsell-colored")
      expect(sidebar).to have_css("[data-name='resource_management'] .upsell-colored")
      expect(sidebar).to have_css("[data-name='team_planners'] .upsell-colored")
      expect(drawer_paths).to include(*enterprise_paths)
      expect(page).to have_css("#op-app-header--modules-menu-list .upsell-colored", visible: :all, count: 3)
    end

    it "restores submenu upsells" do
      get work_packages_menu_path

      expect(page).to have_link(I18n.t("js.work_packages.default_queries.shared_with_me"))
    end
  end
end
