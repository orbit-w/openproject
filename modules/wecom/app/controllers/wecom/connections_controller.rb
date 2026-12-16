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
    before_action :require_admin
    before_action :load_connection

    layout "admin"
    menu_item :wecom

    def show
      load_directory
    end

    def update
      if @connection.update(connection_params)
        flash[:notice] = I18n.t(:notice_successful_update)
        redirect_to wecom_connection_path, status: :see_other
      else
        load_directory
        render :show, status: :unprocessable_content
      end
    end

    def synchronize
      return render_404 unless @connection.persisted?

      SynchronizationJob.perform_later(manual: true)
      flash[:notice] = I18n.t("wecom.sync_started")
      redirect_to wecom_connection_path, status: :see_other
    end

    private

    def load_connection
      @connection = Connection.current
    end

    def load_directory
      @departments = @connection.departments.includes(:group).order(:external_id)
      @members = @connection.members.includes(:user, :department).order(:name).paginate(page: params[:page], per_page: 50)
    end

    def connection_params
      params.expect(wecom_connection: %i[corp_id agent_id wecom_secret login_enabled sync_enabled auto_create_users])
    end
  end
end
