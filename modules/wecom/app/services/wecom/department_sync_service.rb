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
  class DepartmentSyncService
    def initialize(connection, snapshot)
      @connection = connection
      @snapshot = snapshot
      @groups = {}
    end

    def call
      pending = @snapshot.departments.dup
      until pending.empty?
        ready = pending.reject { |_, attrs| pending.key?(attrs[:parent_external_id]) }
        ready.each { |id, attrs| synchronize!(id, attrs) }
        pending.except!(*ready.keys)
      end
      mark_absent
    end

    private

    def mark_absent
      @connection.departments.where.not(external_id: @snapshot.departments.keys).update_all(in_scope: false)
    end

    def synchronize!(id, attrs)
      department = @connection.departments.find_or_initialize_by(external_id: id)
      parent_id = @groups[attrs[:parent_external_id]]&.id
      result = update_group(department.group, attrs[:name], parent_id)
      raise Error, result.message unless result.success?

      department.update!(**attrs, group: result.result, in_scope: true)
      @groups[id] = result.result
    end

    def update_group(group, name, parent_id)
      if group
        Groups::UpdateService.new(user: User.system, model: group, contract_class: Groups::SyncUpdateContract)
              .call(name:, parent_id:)
      else
        Groups::CreateService.new(user: User.system, contract_class: Groups::SyncCreateContract)
              .call(name:, parent_id:, organizational_unit: true)
      end
    end
  end
end
