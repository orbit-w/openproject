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

module Wecom::Members
  class RowComponent < OpPrimer::BorderBoxRowComponent
    delegate :name, :external_id, to: :model

    def department
      model.department&.name || I18n.t(:label_none)
    end

    def status
      render(Primer::Beta::Label.new(scheme: model.available? ? :success : :secondary)) do
        I18n.t(model.available? ? "wecom.available" : "wecom.unavailable")
      end
    end

    def account
      return linked_account if model.user

      link = link_to(I18n.t("wecom.bind"), edit_wecom_member_path(model))
      safe_join([link, provisioning_error])
    end

    private

    def linked_account
      path = edit_user_path(model.user)
      return link_to(model.user.login, path, class: "d-inline-block") unless model.placeholder_email?

      link = link_to(I18n.t("wecom.add_email"), path)
      safe_join([link, provisioning_error || missing_email_hint])
    end

    def missing_email_hint
      render(Primer::Beta::Text.new(tag: :p, color: :muted, font_size: :small, mb: 0)) do
        I18n.t("wecom.missing_email_hint")
      end
    end

    def provisioning_error
      return if model.provisioning_error.blank?

      render(Primer::Beta::Text.new(tag: :p, color: :danger, font_size: :small, mb: 0)) { model.provisioning_error }
    end
  end
end
