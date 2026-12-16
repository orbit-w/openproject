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
    def initialize(member)
      @member = member
    end

    def call
      return ServiceResult.success(result: @member.user) if @member.user
      return failure("inactive") unless @member.available?
      return failure("email_required") if @member.email.blank?
      return failure("email_taken") if email_taken?

      create_user
    rescue ActiveRecord::RecordInvalid, Error => e
      @member.reload
      ServiceResult.failure(message: e.message)
    end

    private

    def email_taken?
      User.exists?(["LOWER(mail) = ?", @member.email.downcase])
    end

    def create_user
      result = nil
      Member.transaction(requires_new: true) do
        result = Users::CreateService.new(user: User.system).call(attributes)
        if result.success?
          @member.update!(user: result.result, provisioned: true, provisioning_error: nil)
          MembershipService.new(@member).call
        end
      end
      result
    end

    def attributes
      name = @member.name.split(/\s+/, 2)
      {
        login: "wecom_#{Digest::SHA256.hexdigest([@member.connection.corp_id, @member.external_id].join(':'))[0, 32]}",
        firstname: name.first,
        lastname: name.second.presence || @member.external_id,
        mail: @member.email,
        status: User.statuses[:active],
        identity_url: @member.identity_url
      }
    end

    def failure(key)
      ServiceResult.failure(message: I18n.t("wecom.errors.#{key}"))
    end
  end
end
