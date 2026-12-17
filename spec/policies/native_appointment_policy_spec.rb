require 'rails_helper'

RSpec.describe NativeAppointmentPolicy do
  let(:account) { create(:account, erp_enabled: true) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:context) { { user: agent, account: account, account_user: agent.account_users.first } }
  let(:native) { build(:appointment, account: account) }
  let(:mirrored) { build(:appointment, account: account, erp_source: create(:erp_source), external_id: '1') }

  it 'lets any member book and change native appointments on the Padrão plan' do
    expect(described_class.new(context, Appointment)).to be_create
    expect(described_class.new(context, native)).to be_update
  end

  it "keeps appointments mirrored from the clinic's ERP read only" do
    expect(described_class.new(context, mirrored)).not_to be_update
    expect(described_class.new(context, mirrored)).not_to be_destroy
  end

  it 'refuses every write on the Free plan, but lets members read' do
    account.update!(erp_enabled: false)

    expect(described_class.new(context, Appointment)).not_to be_create
    expect(described_class.new(context, native)).not_to be_update
    expect(described_class.new(context, ScheduleBlock)).to be_index
  end
end
