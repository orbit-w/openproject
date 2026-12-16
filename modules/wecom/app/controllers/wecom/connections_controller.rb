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

module Wecom
  class ConnectionsController < ::ApplicationController
    include PaginationHelper

    before_action :require_admin
    before_action :load_connection

    layout "admin"
    menu_item :wecom

    def show
      @tab = @connection.persisted? && params[:tab] == "directory" ? :directory : :settings
      @feedback = inline_feedback
      load_directory if @tab == :directory
    end

    def update
      if @connection.update(connection_params)
        flash[:notice] = I18n.t(:notice_successful_update)
        redirect_to wecom_connection_path, status: :see_other
      else
        render :show, status: :unprocessable_content
      end
    end

    def synchronize
      return render_404 unless @connection.persisted?

      SynchronizationJob.perform_later(manual: true)
      flash[:_wecom_sync_queued] = true
      redirect_to wecom_connection_path(tab: :directory), status: :see_other
    end

    def test_connection
      return render_404 unless @connection.persisted?

      check_application
      redirect_to wecom_connection_path, status: :see_other
    end

    private

    def check_application
      application = Client.new(@connection, cache: ActiveSupport::Cache::NullStore.new).application
      show_application_status(application)
    rescue Client::ApiError => e
      flash[:error] = I18n.t("wecom.check.api_failed", code: e.code)
    rescue Error, ActiveSupport::MessageEncryptor::InvalidMessage
      flash[:error] = I18n.t("wecom.check.connection_failed")
    end

    def show_application_status(application)
      if application["agentid"].to_s != @connection.agent_id
        flash[:error] = I18n.t("wecom.check.wrong_agent")
      elsif [1, "1", true].include?(application["close"])
        flash[:error] = I18n.t("wecom.check.app_disabled")
      else
        flash[:notice] = I18n.t("wecom.check.app_verified")
      end
    end

    def load_connection
      @connection = Connection.current
    end

    def inline_feedback
      messages = flash.to_hash.slice("notice", "error").select { |_, message| message.is_a?(String) }
      messages.each_key { |key| flash.delete(key) }
      messages
    end

    def load_directory
      @departments = @connection.departments.order(:external_id)
      @members = paginate_within_bounds(@connection.members.includes(:user, :department).order(:name, :id))
      @sync_error = sync_error_message if @connection.last_sync_error.present?
    end

    def sync_error_message
      error = @connection.last_sync_error
      code = error[/\AWeCom API error (-?\d+)\z/, 1]
      return I18n.t("wecom.sync_api_failed", code:) if code

      I18n.t("wecom.sync_failed", error:)
    end

    def connection_params
      params.expect(wecom_connection: %i[corp_id agent_id wecom_secret login_enabled sync_enabled auto_create_users])
    end
  end
end
