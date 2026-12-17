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

RSpec.describe "Wiki administration navigation", type: :rails_request do
  let(:internal_path) { admin_settings_internal_wiki_provider_path }
  let(:external_path) { admin_settings_wiki_providers_path }

  before do
    login_as create(:admin)
    create(:internal_wiki_provider)
  end

  it "opens project wikis directly from the administration overview and sidebar" do
    get admin_index_path

    expect(page).to have_css(".menu-block[href$='#{internal_path}']")
    expect(page).to have_css("#wiki_providers-wrapper a[href$='#{internal_path}']")
    expect(page).to have_no_css("a[href$='#{external_path}']", visible: :all)
  end

  it "redirects a bookmarked upsell to project wikis without advertising an unavailable provider" do
    get external_path
    expect(response).to redirect_to(internal_path)
    follow_redirect!

    expect(page).to have_checked_field(I18n.t("wikis.admin.internal_provider_form.checkbox_label"))
    expect(page).to have_no_text(I18n.t("wikis.admin.internal_provider_form.checkbox_caption"))
    expect(page).to have_css(".PageHeader-parentLink[href='#{admin_index_path}']")
    expect(page).to have_no_css("a[href$='#{external_path}']", visible: :all)
  end

  it "keeps existing providers manageable without showing the promotion" do
    provider = create(:xwiki_provider)
    get external_path

    expect(page).to have_text(provider.name)
    expect(page).to have_css("[data-name='external_wiki_providers']")
    expect(page).to have_no_css("[data-test-selector='wiki-providers-create-new-button']")
    expect(page).not_to have_enterprise_banner
  end

  it "keeps the external provider setup for licensed administrators", with_ee: [:xwiki_integration] do
    get external_path

    expect(page).to have_css("[data-name='external_wiki_providers']")
    expect(page).to have_css("[data-test-selector='wiki-providers-create-new-button']")
  end

  it "restores the external provider landing page when upsells are enabled", with_config: { ee_hide_sidebar_upsells: false } do
    get external_path

    expect(page).to have_css("#wiki_providers-wrapper a[href$='#{external_path}']")
    expect(page).to have_enterprise_banner
  end
end
