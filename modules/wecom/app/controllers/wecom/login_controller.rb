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
  class LoginController < ::ApplicationController
    include Accounts::UserLogin

    skip_before_action :check_if_login_required
    no_authorization_required! :show, :create, :callback
    before_action :disable_api
    before_action :require_admin, only: :test_login
    before_action :load_connection
    before_action :prevent_response_caching
    before_action :use_callback_origin, only: %i[show create test_login]

    layout "no_menu"

    def show
      return redirect_after_login(User.current) if User.current.logged?

      render_handoff(wecom_login_path)
    end

    def create
      start_authorization(back_url: params[:back_url].to_s)
    end

    def test_login
      if request.post?
        start_authorization(test_admin_id: User.current.id)
      else
        render_handoff(wecom_test_login_path)
      end
    end

    def callback
      response.headers["Referrer-Policy"] = "no-referrer"
      pending = session.delete(:wecom_login)&.with_indifferent_access
      return finish_test_login(pending) if pending&.key?(:test_admin_id)
      return render_404 unless @connection.login_enabled?
      return login_failure(I18n.t("wecom.errors.session_missing")) unless pending

      complete_login(pending)
    end

    private

    def disable_api
      head :not_acceptable if api_request?
    end

    def load_connection
      @connection = Connection.current
      return render_404 unless @connection.persisted?

      render_404 if action_name.in?(%w[show create]) && !@connection.login_enabled?
    end

    def use_callback_origin
      origin = URI(@connection.callback_url).origin
      return if origin.casecmp?(request.base_url)

      path = action_name == "test_login" ? wecom_test_login_path : wecom_login_path(back_url: params[:back_url].presence)
      redirect_to origin + path, status: :see_other, allow_other_host: true
    end

    def render_handoff(path)
      append_content_security_policy_directives(form_action: ["https://login.work.weixin.qq.com", "https://open.weixin.qq.com"])
      render :show, locals: { authorization_path: path }
    end

    def start_authorization(**context)
      state = SecureRandom.hex(32)
      session[:wecom_login] = context.merge(state:, expires_at: 5.minutes.from_now.to_i,
                                            fingerprint: @connection.credential_fingerprint)
      redirect_to authorization_url(state), allow_other_host: true
    end

    def finish_test_login(pending)
      return head :forbidden unless User.current.active_admin? && User.current.id == pending[:test_admin_id]

      result = verification_result(pending)
      flash[result.success? ? :notice : :error] = result.message
      redirect_to wecom_connection_path
    end

    def verification_result(pending)
      return ServiceResult.failure(message: I18n.t("wecom.errors.invalid_state")) unless valid_callback?(pending)

      AuthenticateService.new(@connection).verify_identity(params.expect(:code))
    end

    def authorization_url(state)
      query = { appid: @connection.corp_id, agentid: @connection.agent_id, redirect_uri: @connection.callback_url, state: }
      if request.user_agent.to_s.match?(/wxwork/i)
        query[:response_type] = "code"
        query[:scope] = "snsapi_base"
        "https://open.weixin.qq.com/connect/oauth2/authorize?#{URI.encode_www_form(query)}#wechat_redirect"
      else
        query[:login_type] = "CorpApp"
        "https://login.work.weixin.qq.com/wwlogin/sso/login?#{URI.encode_www_form(query)}"
      end
    end

    def valid_callback?(pending)
      valid_pending?(pending) && valid_state?(pending) && valid_code?
    end

    def valid_pending?(pending)
      pending[:expires_at].to_i > Time.current.to_i && pending[:fingerprint] == @connection.credential_fingerprint
    end

    def valid_state?(pending)
      state = params[:state]
      state.is_a?(String) && state.present? && ActiveSupport::SecurityUtils.secure_compare(pending[:state].to_s, state)
    end

    def valid_code?
      code = params[:code]
      code.is_a?(String) && code.present? && code.bytesize <= 512
    end

    def complete_login(pending)
      return login_failure(I18n.t("wecom.errors.invalid_state")) unless valid_callback?(pending)

      result = AuthenticateService.new(@connection).call(params.expect(:code))
      return login_failure(result.message) unless result.success?

      params[:back_url] = pending[:back_url]
      successful_authentication(result.result)
    end

    def login_failure(message)
      flash[:error] = message
      redirect_to signin_path
    end
  end
end
