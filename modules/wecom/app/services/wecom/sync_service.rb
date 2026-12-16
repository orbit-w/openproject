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
  class SyncService
    def initialize(connection, client: Client.new(connection))
      @connection = connection
      @client = client
    end

    def call
      @connection.with_lock do
        snapshot = DirectorySnapshot.new(@client).read!
        DepartmentSyncService.new(@connection, snapshot).call
        synchronize_members!(snapshot)
        @connection.update!(last_synced_at: Time.current, last_sync_error: nil)
      end
      ServiceResult.success(result: @connection)
    rescue Error, ActiveRecord::RecordInvalid, KeyError => e
      @connection.reload.update!(last_sync_error: e.message.truncate(255))
      ServiceResult.failure(result: @connection, message: e.message)
    end

    private

    def synchronize_members!(snapshot)
      snapshot.members.each_value { |attrs| synchronize_member!(attrs) }
      @connection.members.where.not(external_id: snapshot.members.keys).find_each do |member|
        member.update!(in_scope: false)
        reconcile!(member)
      end
    end

    def synchronize_member!(attrs)
      member = update_member!(attrs)
      provision!(member) if @connection.auto_create_users? && member.available? && member.user.nil?
      reconcile!(member)
    end

    def update_member!(attrs)
      member = @connection.members.find_or_initialize_by(external_id: attrs[:external_id])
      department = @connection.departments.find_by!(external_id: attrs[:department_external_id])
      member.assign_attributes(attrs.except(:department_external_id, :email).merge(department:, in_scope: true))
      member.email = attrs[:email] if attrs[:email].present?
      member.save!
      member
    end

    def provision!(member)
      result = ProvisionUserService.new(member).call
      member.update!(provisioning_error: result.success? ? nil : result.message.truncate(255))
    end

    def reconcile!(member)
      MembershipService.new(member).call
      return if member.available? || !member.user

      Sessions::DropAllSessionsService.call!(member.user)
      member.user.locked! if member.provisioned? && member.user.active?
    end
  end
end
