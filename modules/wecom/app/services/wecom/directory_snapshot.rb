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
  class DirectorySnapshot
    attr_reader :departments, :members

    def initialize(client)
      @client = client
      @departments = {}
      @members = {}
    end

    def read!
      read_departments!
      validate_hierarchy!
      read_members!
      self
    rescue KeyError, TypeError, ArgumentError, NoMethodError
      raise Error, "Invalid WeCom directory response"
    end

    private

    def read_departments!
      entries = @client.departments
      raise Error, "WeCom returned no departments" unless entries.is_a?(Array) && entries.any?

      entries.each { |entry| read_department!(entry) }
    end

    def read_department!(entry)
      id = Integer(entry.fetch("id"))
      name = entry.fetch("name")
      raise Error, "Invalid or duplicate WeCom department" if id <= 0 || departments.key?(id) || !valid_name?(name)

      departments[id] = { external_id: id, name:, parent_external_id: Integer(entry.fetch("parentid")) }
    end

    def validate_hierarchy!
      departments.each_key do |id|
        seen = Set.new
        while departments.key?(id)
          raise Error, "WeCom department hierarchy contains a cycle" unless seen.add?(id)

          id = departments.fetch(id).fetch(:parent_external_id)
        end
      end
    end

    def read_members!
      departments.each_key do |id|
        entries = @client.members(id)
        raise Error, "Invalid WeCom members response" unless entries.is_a?(Array)

        entries.each { |entry| read_member!(entry) }
      end
    end

    def read_member!(entry)
      attrs = member_attributes(entry)
      userid = attrs.fetch(:external_id)
      if members.key?(userid) && members[userid] != attrs
        raise Error, "WeCom member changed during synchronization; retry"
      end

      members[userid] = attrs
    end

    def primary_department(entry)
      memberships = entry.fetch("department").map { |id| Integer(id) }.select { |id| departments.key?(id) }
      raise Error, "WeCom member has no visible department" if memberships.empty?

      primary = entry["main_department"].to_i
      memberships.include?(primary) ? primary : memberships.first
    end

    def member_attributes(entry)
      userid = entry.fetch("userid")
      name = entry.fetch("name")
      status = Integer(entry.fetch("status"))
      raise Error, "Invalid WeCom member" unless valid_name?(userid) && valid_name?(name) && [1, 2, 4, 5].include?(status)

      { external_id: userid, name:, remote_status: status, department_external_id: primary_department(entry),
        email: entry["biz_mail"].presence || entry["email"].presence }
    end

    def valid_name?(value)
      value.is_a?(String) && value.present?
    end
  end
end
