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
  class MembershipService
    def initialize(member)
      @member = member
    end

    def call
      user = @member.user
      return unless user

      target = target_group
      former = user.department
      return if former == target

      remove_former_membership!(former, target) if former
      update_group!(target, add_user_ids: [user.id]) if target
    end

    private

    def target_group
      @member.department.group if @member.available? && @member.department&.in_scope?
    end

    def remove_former_membership!(former, target)
      unless former.wecom_department&.connection_id == @member.connection_id
        raise Error, I18n.t("wecom.errors.department_conflict") if target

        return
      end
      update_group!(former, remove_user_ids: [@member.user_id])
    end

    def update_group!(group, attrs)
      result = Groups::UpdateService.new(user: User.system, model: group, contract_class: Groups::SyncUpdateContract).call(attrs)
      raise Error, result.message unless result.success?
    end
  end
end
