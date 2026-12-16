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
  class AuthenticateService
    def initialize(connection, client: Client.new(connection))
      @connection = connection
      @client = client
      @fingerprint = connection.credential_fingerprint
    end

    def call(code)
      return failure("login_disabled") unless @connection.login_enabled?

      userid = userid_for(code)
      return failure("not_a_member") unless userid.is_a?(String) && userid.present?

      profile = @client.member(userid)
      return failure("inactive") unless active_profile?(profile, userid)

      @connection.with_lock { authenticate_member!(userid, profile) }
    rescue Error, KeyError, ActiveSupport::MessageEncryptor::InvalidMessage
      failure("authentication_failed")
    end

    private

    def userid_for(code)
      identity = @client.identity(code)
      identity["userid"].presence || identity["UserId"].presence
    end

    def active_profile?(profile, userid)
      profile["userid"] == userid && profile["status"] == 1
    end

    def authenticate_member!(userid, profile)
      return failure("login_disabled") unless configuration_unchanged?

      member = @connection.members.find_by(external_id: userid)
      return failure("not_synchronized") unless member&.available?

      provision(member, profile) if member.user.nil? && @connection.auto_create_users?
      user_result(member.user)
    end

    def configuration_unchanged?
      @connection.login_enabled? && @connection.credential_fingerprint == @fingerprint
    end

    def user_result(user)
      return failure("account_required") unless user
      return failure("inactive") unless user.active?

      ServiceResult.success(result: user)
    end

    def provision(member, profile)
      email = profile["biz_mail"].presence || profile["email"].presence
      member.update!(email:) if email.present?
      ProvisionUserService.new(member).call
    end

    def failure(key)
      ServiceResult.failure(message: I18n.t("wecom.errors.#{key}"))
    end
  end
end
