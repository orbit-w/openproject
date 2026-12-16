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

RSpec.describe Wecom::SynchronizationJob do
  it "does nothing before configuration" do
    allow(Wecom::SyncService).to receive(:new)
    described_class.perform_now
    expect(Wecom::SyncService).not_to have_received(:new)
  end

  it "does nothing when the schedule is disabled" do
    create(:wecom_connection, sync_enabled: false)
    allow(Wecom::SyncService).to receive(:new)
    described_class.perform_now
    expect(Wecom::SyncService).not_to have_received(:new)
  end

  it "runs manual synchronization with the schedule disabled" do
    connection = create(:wecom_connection, sync_enabled: false)
    service = instance_double(Wecom::SyncService, call: ServiceResult.success)
    allow(Wecom::SyncService).to receive(:new).with(connection).and_return(service)
    described_class.perform_now(manual: true)
    expect(service).to have_received(:call)
  end
end
