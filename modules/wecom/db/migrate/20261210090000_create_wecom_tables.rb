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

class CreateWecomTables < ActiveRecord::Migration[8.1]
  def change
    create_connections
    create_departments
    create_members
  end

  private

  def create_connections
    create_table :wecom_connections do |t|
      t.string :corp_id, null: false
      t.string :agent_id, null: false
      t.text :encrypted_secret, null: false
      t.boolean :login_enabled, null: false, default: false
      t.boolean :sync_enabled, null: false, default: false
      t.boolean :auto_create_users, null: false, default: false
      t.datetime :last_synced_at
      t.string :last_sync_error
      t.timestamps
    end
    add_check_constraint :wecom_connections, "id = 1", name: "wecom_single_connection"
  end

  def create_departments
    create_table :wecom_departments do |t|
      t.references :connection, null: false, foreign_key: { to_table: :wecom_connections }
      t.bigint :external_id, null: false
      t.bigint :parent_external_id
      t.string :name, null: false
      t.references :group, foreign_key: { to_table: :users, on_delete: :nullify }
      t.boolean :in_scope, null: false, default: true
      t.timestamps
    end
    add_index :wecom_departments, %i[connection_id external_id], unique: true
    add_index :wecom_departments, :group_id, unique: true, name: "wecom_unique_department_group"
  end

  def create_members
    create_table :wecom_members do |t|
      t.references :connection, null: false, foreign_key: { to_table: :wecom_connections }
      t.string :external_id, null: false
      t.string :name, null: false
      t.string :email
      t.integer :remote_status, null: false
      t.boolean :in_scope, null: false, default: true
      t.boolean :provisioned, null: false, default: false
      t.references :department, foreign_key: { to_table: :wecom_departments }
      t.references :user, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :provisioning_error
      t.timestamps
    end
    add_index :wecom_members, %i[connection_id external_id], unique: true
    add_index :wecom_members, :user_id, unique: true, name: "wecom_unique_member_user"
  end
end
