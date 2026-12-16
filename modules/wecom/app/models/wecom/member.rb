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
  class Member < ApplicationRecord
    belongs_to :connection
    belongs_to :department, optional: true
    belongs_to :user, optional: true

    validates :external_id, presence: true, uniqueness: { scope: :connection_id }, length: { maximum: 128 }
    validates :user_id, uniqueness: true, allow_nil: true
    validates :name, presence: true

    def available?
      in_scope? && remote_status == 1
    end

    def identity_url
      "#{connection.auth_provider.slug}:#{external_id}"
    end

    def account_login
      "wecom_#{Digest::SHA256.hexdigest([connection.corp_id, external_id].join(':'))[0, 32]}"
    end

    def placeholder_email
      "#{account_login}@noemail.invalid"
    end

    def placeholder_email?
      provisioned? && user&.mail == placeholder_email
    end

    def auto_provision?
      connection.auto_create_users? && available? && (user_id.nil? || placeholder_email?)
    end
  end
end
