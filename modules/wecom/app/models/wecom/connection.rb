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
  class Connection < ApplicationRecord
    has_many :departments, dependent: :restrict_with_error
    has_many :members, dependent: :restrict_with_error

    validates :corp_id, :agent_id, :encrypted_secret, presence: true
    validates :corp_id, format: { with: /\A[a-zA-Z0-9_-]+\z/ }, length: { maximum: 128 }
    validates :agent_id, format: { with: /\A[1-9]\d*\z/ }, length: { maximum: 20 }
    validate :unchanged_corporation

    def self.current
      find_by(id: 1) || new(id: 1)
    end

    def wecom_secret
      return if encrypted_secret.blank?

      encryptor.decrypt_and_verify(encrypted_secret, purpose: "wecom")
    end

    def wecom_secret=(value)
      return if value.blank?

      self.encrypted_secret = encryptor.encrypt_and_sign(value, purpose: "wecom")
    end

    def auth_provider
      Wecom::AuthProvider.find_or_create_by!(slug: "wecom-#{id}") do |provider|
        provider.display_name = "WeCom (#{corp_id})"
        provider.creator = User.system
        provider.available = false
      end
    end

    def callback_url
      OpenProject::StaticRouting::StaticUrlHelpers.new.wecom_callback_url
    end

    def callback_host
      URI(callback_url).hostname.to_s.downcase
    end

    def local_callback?
      host = callback_host
      return true if host == "localhost" || host.end_with?(".localhost")
      return false unless host.match?(/\A[\d.]+\z/) || host.include?(":")

      IPAddr.new(host).loopback?
    rescue IPAddr::InvalidAddressError
      false
    end

    def credential_fingerprint
      Digest::SHA256.hexdigest([corp_id, agent_id, encrypted_secret].join("\0"))
    end

    private

    def encryptor
      key = Rails.application.key_generator.generate_key("openproject-wecom", 32)
      ActiveSupport::MessageEncryptor.new(key, cipher: "aes-256-gcm")
    end

    def unchanged_corporation
      errors.add(:corp_id, :immutable) if persisted? && corp_id_changed?
    end
  end
end
