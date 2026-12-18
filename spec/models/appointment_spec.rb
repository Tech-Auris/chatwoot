require 'rails_helper'

RSpec.describe Appointment do
  describe '.next_of' do
    let(:overdue) { described_class.new(scheduled_for: 2.days.ago) }
    let(:soon) { described_class.new(scheduled_for: 1.day.from_now) }
    let(:later) { described_class.new(scheduled_for: 5.days.from_now) }

    it 'picks the nearest upcoming appointment' do
      expect(described_class.next_of([later, overdue, soon])).to eq(soon)
    end

    it 'falls back to the latest one when none is upcoming' do
      older = described_class.new(scheduled_for: 10.days.ago)

      expect(described_class.next_of([older, overdue])).to eq(overdue)
    end

    it 'returns nil without appointments' do
      expect(described_class.next_of([])).to be_nil
    end
  end

  describe 'overlap constraint' do
    let(:account) { create(:account) }
    let(:professional) { create(:professional, account: account) }
    let(:starts) { Time.zone.parse('2026-12-21 12:00:00 UTC') }

    def native(**attributes)
      create(:appointment, account: account, professional: professional, scheduled_for: starts, ends_at: starts + 30.minutes, **attributes)
    end

    it 'refuses two open appointments of the same professional that overlap, in the database' do
      native

      expect { native(scheduled_for: starts + 15.minutes, ends_at: starts + 45.minutes) }
        .to raise_error(ActiveRecord::StatementInvalid) { |error| expect(error.cause.class.name).to eq('PG::ExclusionViolation') }
    end

    it 'lets walk-ins, cancelled, back-to-back and ERP-synced appointments through' do
      native

      expect { native(walk_in: true) }.not_to raise_error
      expect { native(status: :canceled) }.not_to raise_error
      expect { native(scheduled_for: starts + 30.minutes, ends_at: starts + 60.minutes) }.not_to raise_error
      expect { native(erp_source: create(:erp_source), external_id: '1') }.not_to raise_error
    end
  end
end
