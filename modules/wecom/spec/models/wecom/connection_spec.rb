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

RSpec.describe Wecom::Connection do
  subject(:connection) { create(:wecom_connection) }

  it "stores an authenticated encrypted secret and preserves it on a blank update" do
    expect(connection.encrypted_secret).not_to include("test-application-secret")
    connection.update!(wecom_secret: "")
    expect(connection.reload.wecom_secret).to eq("test-application-secret")
  end

  it "rejects changing the corporation of existing identities" do
    expect(connection.update(corp_id: "another-corporation")).to be(false)
  end

  it "invalidates the credential fingerprint when credentials change" do
    expect { connection.update!(wecom_secret: "replacement") }.to change(connection, :credential_fingerprint)
  end
end
