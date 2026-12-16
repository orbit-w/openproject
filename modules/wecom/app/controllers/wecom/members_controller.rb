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
  class MembersController < ::ApplicationController
    before_action :require_admin
    before_action :load_member

    layout "admin"
    menu_item :wecom

    def edit; end

    def update
      result = bind_user
      if result.success?
        flash[:notice] = I18n.t(:notice_successful_update)
        redirect_to wecom_connection_path(tab: :directory), status: :see_other
      else
        flash.now[:error] = result.message
        render :edit, status: :unprocessable_content
      end
    end

    private

    def bind_user
      BindUserService.new(@member, current_user: current_user).call(**member_params.to_h.symbolize_keys)
    end

    def load_member
      @member = Connection.current.members.find(params.expect(:id))
    end

    def member_params
      params.expect(wecom_member: %i[user_id email])
    end
  end
end
