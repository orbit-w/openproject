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
  class ProvisionUserService
    def self.provision_automatically(member, email: nil)
      return unless member.auto_provision?

      member.update!(email:) if email.present?
      return if member.user_id && member.email.blank?

      result = new(member).call
      member.update!(provisioning_error: result.success? ? nil : result.message.truncate(255))
    end

    def initialize(member)
      @member = member
    end

    def call
      return failure("inactive") unless @member.available?
      return update_placeholder if @member.user

      mail = account_email
      return failure("email_required") if mail.blank?
      return failure("email_taken") if email_taken?(mail)

      create_user(mail)
    rescue ActiveRecord::RecordInvalid, Error => e
      @member.reload
      ServiceResult.failure(message: e.message)
    end

    private

    def account_email
      return @member.email if @member.email.present?

      @member.placeholder_email if @member.connection.auto_create_users?
    end

    def email_taken?(email)
      User.exists?(["LOWER(mail) = ?", email.strip.downcase])
    end

    def update_placeholder
      user = @member.user.reload(lock: true)
      mail = @member.email
      return ServiceResult.success(result: user) unless @member.auto_provision? && mail.present?
      return failure("email_manual_update") if user.admin? || !user.active?
      return failure("email_conflict") if email_taken?(mail)

      Users::UpdateService.new(user: User.system, model: user).call(mail:)
    end

    def create_user(mail)
      result = nil
      Member.transaction(requires_new: true) do
        result = Users::CreateService.new(user: User.system).call(attributes(mail))
        if result.success?
          @member.update!(user: result.result, provisioned: true, provisioning_error: nil)
          MembershipService.new(@member).call
        end
      end
      result
    end

    def attributes(mail)
      name = @member.name.split(/\s+/, 2)
      {
        login: @member.account_login,
        firstname: name.first,
        lastname: name.second.presence || @member.external_id,
        mail:,
        status: User.statuses[:active],
        identity_url: @member.identity_url
      }
    end

    def failure(key)
      ServiceResult.failure(message: I18n.t("wecom.errors.#{key}"))
    end
  end
end
