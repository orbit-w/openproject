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

require "open_project/plugins"

module OpenProject::Wecom
  class Engine < ::Rails::Engine
    engine_name :openproject_wecom

    include OpenProject::Plugins::ActsAsOpEngine

    register "openproject-wecom", bundled: true do
      menu :admin_menu,
           :wecom,
           :wecom_connection_path,
           parent: :authentication,
           caption: ->(*) { I18n.t("wecom.title") }
    end

    include_module "Groups::WecomSynchronization", into: "Group"
    include_module "Users::WecomMembership", into: "User"

    add_cron_jobs do
      { "Wecom::SynchronizationJob": { cron: "*/30 * * * *", class: "Wecom::SynchronizationJob" } }
    end

    initializer "wecom.filter_parameters" do |app|
      app.config.filter_parameters += %i[wecom_secret encrypted_secret code state]
    end

    config.to_prepare do
      OpenProject::Wecom::Hooks
      ::Wecom::AuthProvider
    end
  end
end
