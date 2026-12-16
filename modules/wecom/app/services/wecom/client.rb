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

require "net/http"
require "json"

module Wecom
  class Client
    API_ROOT = "https://qyapi.weixin.qq.com/cgi-bin/"
    TOKEN_ERRORS = [40014, 42001].freeze

    class ApiError < Error
      attr_reader :code

      def initialize(code)
        @code = code
        super("WeCom API error #{code}")
      end
    end

    def initialize(connection, cache: Rails.cache)
      @connection = connection
      @cache = cache
    end

    def departments
      get("department/list").fetch("department")
    end

    def members(department_id)
      get("user/list", department_id:, fetch_child: 0).fetch("userlist")
    end

    def identity(code)
      get("auth/getuserinfo", code:)
    end

    def member(userid)
      get("user/get", userid:)
    end

    def application
      get("agent/get", agentid: @connection.agent_id)
    end

    private

    def get(path, params = {})
      data = request(path, params.merge(access_token: access_token))
      if TOKEN_ERRORS.include?(data["errcode"])
        @cache.delete(token_cache_key)
        data = request(path, params.merge(access_token: access_token))
      end
      check_response!(data)
      data
    end

    def access_token
      @cache.read(token_cache_key) || refresh_token
    end

    def refresh_token
      data = request("gettoken", corpid: @connection.corp_id, corpsecret: @connection.wecom_secret)
      check_response!(data)
      token = data.fetch("access_token")
      ttl = Integer(data.fetch("expires_in"))
      raise Error, "Invalid WeCom token response" unless token.is_a?(String) && token.present? && ttl > 60

      @cache.write(token_cache_key, token, expires_in: [ttl - 60, 7_140].min)
      token
    rescue KeyError, ArgumentError, TypeError
      raise Error, "Invalid WeCom token response"
    end

    def token_cache_key
      "wecom/access-token/#{@connection.credential_fingerprint}"
    end

    def request(path, params)
      uri = URI("#{API_ROOT}#{path}")
      uri.query = URI.encode_www_form(params)
      data = JSON.parse(http_get(uri).body)
      raise Error, "Invalid WeCom response" unless data.is_a?(Hash)

      data
    rescue JSON::ParserError, KeyError, ArgumentError, TypeError
      raise Error, "Invalid WeCom response"
    rescue Timeout::Error, SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError
      raise Error, "WeCom connection failed"
    end

    def http_get(uri)
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: true, open_timeout: 5, read_timeout: 15) do |http|
        http.get(uri.request_uri)
      end
      raise Error, "WeCom HTTP error #{response.code}" unless response.is_a?(Net::HTTPSuccess)

      response
    end

    def check_response!(data)
      code = data.fetch("errcode", 0)
      raise Error, "Invalid WeCom response" unless code.is_a?(Integer)
      raise ApiError, code unless code.zero?
    end
  end
end
