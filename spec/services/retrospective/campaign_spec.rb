require 'rails_helper'

RSpec.describe Retrospective::Campaign do
  subject(:campaign) { described_class.new(account.reload) }

  let(:account) { create(:account) }
  let(:tz) { ActiveSupport::TimeZone['America/Sao_Paulo'] }
  let(:slides) { [{ 'key' => 'ai_conversations', 'value' => 120 }] }

  before { account.enable_features!(described_class::FEATURE) }

  def store(to: tz.local(2026, 12, 14).end_of_day, stored_slides: slides)
    account.update!(internal_attributes: { described_class::STORAGE_KEY => { 'from' => tz.local(2026, 1, 1).iso8601, 'to' => to.iso8601,
                                                                             'slides' => stored_slides } })
  end

  describe '#compute!' do
    it 'stores the numbers up to the cut-off, overwriting the previous ones' do
      summary = instance_double(Retrospective::YearSummaryService, perform: { 'slides' => slides })
      allow(Retrospective::YearSummaryService).to receive(:new).and_return(summary)
      store(stored_slides: [{ 'key' => 'old' }])

      campaign.compute!(cutoff: described_class::PREVIEW_CUTOFF)

      expect(Retrospective::YearSummaryService).to have_received(:new)
        .with(account: account, from: tz.local(2026, 1, 1), to: tz.local(2026, 12, 9).end_of_day)
      expect(account.reload.internal_attributes[described_class::STORAGE_KEY]).to eq('slides' => slides)
    end

    it 'gives the heavy year queries more than the app-wide statement timeout' do
      timeout = nil
      summary = instance_double(Retrospective::YearSummaryService)
      allow(summary).to receive(:perform) do
        timeout = ActiveRecord::Base.connection.select_value('SHOW statement_timeout')
        { 'slides' => slides }
      end
      allow(Retrospective::YearSummaryService).to receive(:new).and_return(summary)

      campaign.compute!

      expect(timeout).to eq('15min')
    end
  end

  describe '#visible?' do
    before { store }

    it 'is visible from 15/12/2026 to 31/01/2027' do
      travel_to(tz.local(2026, 12, 14, 23)) { expect(campaign.visible?).to be(false) }
      travel_to(tz.local(2026, 12, 15, 0, 1)) { expect(campaign.visible?).to be(true) }
      travel_to(tz.local(2027, 1, 31, 23)) { expect(campaign.visible?).to be(true) }
      travel_to(tz.local(2027, 2, 1, 0, 1)) { expect(campaign.visible?).to be(false) }
    end

    it 'is visible before 15/12 only with the preview on' do
      account.enable_features!(described_class::PREVIEW_FEATURE)

      travel_to(tz.local(2026, 12, 10, 9)) { expect(campaign.visible?).to be(true) }
    end

    it 'is hidden when the account is switched off or has no good numbers' do
      travel_to(tz.local(2026, 12, 20)) do
        account.disable_features!(described_class::FEATURE)
        expect(campaign.visible?).to be(false)

        account.enable_features!(described_class::FEATURE)
        store(stored_slides: [])
        expect(described_class.new(account.reload).visible?).to be(false)
      end
    end
  end
end
