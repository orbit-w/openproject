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
  class BindUserService
    def initialize(member, current_user:)
      @member = member
      @current_user = current_user
    end

    def call(user_id: nil, email: nil)
      return failure("unauthorized") unless @current_user.admin?

      @member.connection.with_lock do
        @member.reload
        validate_member!
        user_id.present? ? bind!(user_id) : provision!(email)
      end
      ServiceResult.success(result: @member)
    rescue Error, ActiveRecord::RecordInvalid, ActiveRecord::RecordNotUnique => e
      ServiceResult.failure(result: @member.reload, message: e.message)
    end

    private

    def validate_member!
      raise Error, I18n.t("wecom.errors.already_bound") if @member.user_id
      raise Error, I18n.t("wecom.errors.inactive") unless @member.available?
    end

    def provision!(email)
      raise Error, I18n.t("wecom.errors.email_required") if email.blank?

      @member.update!(email: email.to_s.strip)
      result = ProvisionUserService.new(@member).call
      raise Error, result.message unless result.success?
    end

    def bind!(user_id)
      user = User.not_builtin.find_by(id: user_id)
      raise Error, I18n.t("wecom.errors.invalid_user") unless user&.active? && user.wecom_member.nil?

      result = Users::UpdateService.new(user: @current_user, model: user).call(identity_url: @member.identity_url)
      raise Error, result.message unless result.success?

      @member.update!(user:, provisioned: false, provisioning_error: nil)
      MembershipService.new(@member).call
    end

    def failure(key)
      ServiceResult.failure(message: I18n.t("wecom.errors.#{key}"))
    end
  end
end
