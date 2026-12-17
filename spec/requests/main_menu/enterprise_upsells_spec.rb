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

  describe "administration" do
    let(:overview_paths) { response.parsed_body.css("a.menu-block").pluck("href") }
    let(:promotion) { "#op-app-header--help-menu-list a[href*='ee-upsell-help-menu']" }

    it "filters both the overview and nested navigation" do
      get admin_index_path

      expect(overview_paths).to include(admin_settings_authentication_path)
      expect(overview_paths).not_to include(custom_style_path)
      expect(overview_paths).not_to include(enterprise_tokens_path)
      expect(sidebar).to have_no_css(".upsell-colored, [data-name='enterprise']", visible: :all)
      expect(sidebar).to have_no_css("[data-name='automations'], [data-name='placeholder_users']", visible: :all)
      expect(sidebar).to have_no_css("[data-name='settings_external_links']", visible: :all)
    end

    it "filters promotions in the shared header across layouts" do
      get home_path
      expect(page).to have_no_css(promotion, visible: :all)

      get admin_index_path
      expect(page).to have_no_css(promotion, visible: :all)
      expect(page).to have_css("#op-app-header--help-menu-list a[href*='user-guide']", visible: :all)

      get "/types/creation_wizard/new"
      expect(response).to have_http_status(:ok)
      expect(page).to have_no_css(promotion, visible: :all)
    end

    it "keeps granted permissions reviewable without offering unused paid ones" do
      role = create(:project_role, permissions: %i[view_work_packages view_internal_comments])
      get edit_role_path(role)

      expect(page).to have_css("input[value=view_internal_comments][checked]", visible: :all)
      expect(page).to have_no_css("input[value=add_internal_comments], input[value=view_team_planner]", visible: :all)

      get "/admin/roles/report"
      expect(page).to have_css("#permissions_#{role.id}_view_internal_comments[checked]", visible: :all)
      expect(page).to have_no_css("#permissions_#{role.id}_view_team_planner", visible: :all)
    end

    it "retains manual token entry without a trial offer" do
      get enterprise_tokens_path

      expect(page).to have_link(href: new_enterprise_token_path)
      expect(page).to have_no_css(".upsell-benefits, a[href*='enterprise_trial']", visible: :all)
    end

    it "retains licensed settings", with_ee: %i[custom_actions define_custom_style capture_external_links] do
      get admin_index_path

      expect(overview_paths).to include(custom_style_path)
      expect(sidebar).to have_css("[data-name='automations']")
      expect(sidebar).to have_css("[data-name='settings_external_links']")
      expect(sidebar).to have_no_css("[data-name='placeholder_users']", visible: :all)
    end

    it "restores both navigation and help promotions when configured", with_config: { ee_hide_sidebar_upsells: false } do
      get admin_index_path

      expect(overview_paths).to include(custom_style_path, enterprise_tokens_path)
      expect(sidebar).to have_css("[data-name='automations'] .upsell-colored")
      expect(page).to have_css(promotion, visible: :all)
    end

    it "only offers available custom field formats when a section exists" do
      create(:project_custom_field_section)
      get admin_settings_project_custom_fields_path

      expect(page).to have_css("a[href*='field_format=string']", visible: :all)
      expect(page).to have_no_css("a[href*='field_format=calculated_value'], a[href*='field_format=hierarchy']", visible: :all)

      get new_admin_settings_project_custom_field_path(field_format: "calculated_value")
      expect(response).to redirect_to(admin_settings_project_custom_fields_path)
    end
  end

  it "keeps free navigation without promotional links on the home and account pages" do
    [home_path, my_account_path].each do |path|
      get path

      expect(page).to have_css("body.ee-upsells-hidden")
      expect(page).to have_css("#op-app-header--help-menu-list a[href*='user-guide']", visible: :all)
      expect(page).to have_no_css("a[href*='ee-upsell'], a[href*='newsletter'], a[href*='enterprise_trial']", visible: :all)
      expect(page).to have_no_css(".op-new-features, .upsell-colored, .op-enterprise-banner", visible: :all)
    end
  end

  it "offers only project creation without portfolio management" do
    get projects_path
    expect(page).to have_link(href: new_project_path)
    expect(page).to have_no_link(href: new_portfolio_path, visible: :all)
    expect(page).to have_no_link(href: new_program_path, visible: :all)

    get new_program_path
    expect(response).to redirect_to(projects_path)
  end

  it "keeps a saved list's existing shares accessible without advertising sharing" do
    query = create(:project_query, user: admin, select: %w[name])
    get projects_path(query_id: query.id)
    expect(page).to have_no_link(href: dialog_project_query_members_path(query), visible: :all)

    create(:project_query_member, entity: query, roles: [create(:view_project_query_role)])
    get projects_path(query_id: query.id)
    expect(page).to have_link(href: dialog_project_query_members_path(query), visible: :all)
  end

  it "preserves enabled paid modules without offering them in the form" do
    get project_settings_modules_path(project)
    expect(page).to have_css("input[type='checkbox'][value='work_package_tracking']")
    %w[resource_management team_planner_view].each do |name|
      expect(page).to have_no_css("input[type='checkbox'][value='#{name}']", visible: :all)
      expect(page).to have_css("input[type='hidden'][name='project[enabled_module_names][]'][value='#{name}']", visible: :all)
    end
  end

  it "retains licensed settings and modules", with_ee: %i[team_planner_view project_creation_wizard internal_comments] do
    get project_settings_modules_path(project)
    expect(page).to have_css("input[type='checkbox'][value='team_planner_view']")
    expect(sidebar).to have_css("[data-name='settings_creation_wizard']", visible: :all)

    get project_settings_work_packages_types_path(project)
    expect(page).to have_link(href: project_settings_work_packages_internal_comments_path(project))
  end

  it "hides promotional tabs and redirects their bookmarks" do
    get project_settings_work_packages_types_path(project)
    expect(sidebar).to have_no_css("[data-name='settings_creation_wizard']", visible: :all)
    expect(page).to have_no_link(href: project_settings_work_packages_internal_comments_path(project), visible: :all)

    get project_settings_creation_wizard_path(project)
    expect(response).to redirect_to(project_settings_general_path(project))
    get project_settings_work_packages_internal_comments_path(project)
    expect(response).to redirect_to(project_settings_work_packages_path(project))
  end

  it "redirects obsolete promotions to the corresponding lists" do
    get notifications_share_upsell_path
    expect(response).to redirect_to(notifications_path)
    get share_upsell_work_packages_path
    expect(response).to redirect_to(work_packages_path)
    get templates_project_meetings_path(project)
    expect(response).to redirect_to(project_meetings_path(project))
    get team_planners_path
    expect(response).to redirect_to(projects_path)
    get portfolios_path
    expect(response).to redirect_to(projects_path)
  end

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

      expect(page).to have_no_css("body.ee-upsells-hidden")
      expect(page).to have_css("#op-app-header--help-menu-list a[href*='ee-upsell-help-menu']", visible: :all)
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
