require 'rails_helper'

RSpec.describe V2::Reports::Home::BusinessHours do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:zone) { ActiveSupport::TimeZone['America/Sao_Paulo'] }

  def next_open_at(local_time)
    described_class.for_inbox(inbox.reload).next_open_at(inbox.id, zone.parse(local_time))
  end

  describe '#next_open_at' do
    context 'without the caixa schedule switched on (Auris default in the account timezone)' do
      it 'keeps a time inside business hours' do
        expect(next_open_at('2027-06-03 10:15')).to eq(zone.parse('2027-06-03 10:15'))
      end

      it 'moves a time after closing to the next morning' do
        expect(next_open_at('2027-06-03 23:10')).to eq(zone.parse('2027-06-04 08:00'))
      end

      it 'moves a time before opening to the same morning' do
        expect(next_open_at('2027-06-04 06:30')).to eq(zone.parse('2027-06-04 08:00'))
      end

      it 'moves Saturday afternoon to Monday morning' do
        expect(next_open_at('2027-06-05 13:00')).to eq(zone.parse('2027-06-07 08:00'))
      end

      it 'uses the account reporting timezone' do
        account.update!(reporting_timezone: 'America/Manaus')
        manaus = ActiveSupport::TimeZone['America/Manaus']

        expect(next_open_at('2027-06-03 23:10')).to eq(manaus.parse('2027-06-04 08:00'))
      end
    end

    context 'with the caixa schedule switched on' do
      before { inbox.update!(working_hours_enabled: true, timezone: 'America/Sao_Paulo') }

      it 'uses the caixa hours' do
        expect(next_open_at('2027-06-03 17:30')).to eq(zone.parse('2027-06-04 09:00'))
      end

      it 'skips the weekend the caixa is closed' do
        expect(next_open_at('2027-06-05 10:00')).to eq(zone.parse('2027-06-07 09:00'))
      end

      it 'keeps the time when the caixa never opens' do
        inbox.working_hours.update_all(closed_all_day: true) # rubocop:disable Rails/SkipsModelValidations

        expect(next_open_at('2027-06-03 23:10')).to eq(zone.parse('2027-06-03 23:10'))
      end
    end
  end
end
