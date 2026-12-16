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
  class ConnectionForm < ApplicationForm
    form do |f|
      f.text_field(name: :corp_id, label: attribute_name(:corp_id), required: true,
                   readonly: model.persisted?, input_width: :large)
      f.text_field(name: :agent_id, label: attribute_name(:agent_id), required: true, input_width: :large)
      f.text_field(name: :wecom_secret, label: attribute_name(:encrypted_secret), type: :password, value: "",
                   autocomplete: "new-password", required: !model.persisted?, input_width: :large,
                   validation_message: model.errors.full_messages_for(:encrypted_secret).to_sentence.presence,
                   caption: I18n.t(model.persisted? ? "wecom.secret_hint" : "wecom.new_secret_hint"))
      f.check_box_group(label: I18n.t("wecom.options")) do |group|
        %i[login_enabled sync_enabled auto_create_users].each do |field|
          group.check_box(name: field, label: I18n.t("wecom.fields.#{field}"))
        end
      end
      f.submit(name: :submit, label: I18n.t(:button_save), scheme: :primary)
    end
  end
end
