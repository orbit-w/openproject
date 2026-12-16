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

require "spec_helper"

RSpec.describe "WeCom administration", :skip_csrf, type: :rails_request do
  let(:admin) { create(:admin) }

  it "rejects non-administrators" do
    login_as(create(:user))
    get wecom_connection_path
    expect(response).to have_http_status(:forbidden)
    post synchronize_wecom_connection_path
    expect(response).to have_http_status(:forbidden)
  end

  it "renders configuration before the first save" do
    login_as(admin)
    get wecom_connection_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(Wecom::Connection.current.callback_url)
  end

  it "saves configuration, never redisplays the secret, and preserves it on blank update" do
    login_as(admin)
    patch wecom_connection_path, params: {
      wecom_connection: { corp_id: "wwexample", agent_id: "1000002", wecom_secret: "secret-for-admin-test", login_enabled: true }
    }
    expect(response).to redirect_to(wecom_connection_path)
    expect(Wecom::Connection.current.wecom_secret).to eq("secret-for-admin-test")
    get wecom_connection_path
    expect(response).to have_http_status(:ok)
    expect(response.body).not_to include("secret-for-admin-test")
    patch wecom_connection_path, params: { wecom_connection: { wecom_secret: "", sync_enabled: true } }
    expect(Wecom::Connection.current.wecom_secret).to eq("secret-for-admin-test")
  end

  it "queues a manual sync independently of the schedule switch" do
    create(:wecom_connection, sync_enabled: false)
    login_as(admin)
    expect { post synchronize_wecom_connection_path }.to have_enqueued_job(Wecom::SynchronizationJob).with(manual: true)
  end

  it "renders the synchronized directory and binding form" do
    connection = create(:wecom_connection)
    department = create(:wecom_department, connection:)
    member = create(:wecom_member, connection:, department:)
    login_as(admin)
    get wecom_connection_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include(member.external_id)
    get edit_wecom_member_path(member)
    expect(response).to have_http_status(:ok)
  end
end
