require 'rails_helper'

RSpec.describe Flows::Clock do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, timezone: 'America/Sao_Paulo', working_hours_enabled: true) }

  before do
    inbox.working_hours.find_by(day_of_week: 5).update!(open_hour: 9, open_minutes: 0, close_hour: 18, close_minutes: 0, closed_all_day: false)
    inbox.working_hours.where(day_of_week: [6, 0]).update_all(closed_all_day: true, open_all_day: false) # rubocop:disable Rails/SkipsModelValidations
    inbox.working_hours.find_by(day_of_week: 1).update!(open_hour: 9, open_minutes: 0, close_hour: 18, close_minutes: 0, closed_all_day: false)
  end

  it 'finds the next opening on Monday from a Friday evening' do
    friday_night = Time.find_zone('America/Sao_Paulo').local(2026, 11, 27, 20, 0)
    travel_to(friday_night) do
      opening = described_class.new(inbox).next_opening
      expect(opening.strftime('%a %H:%M')).to eq('Mon 09:00')
    end
  end
end
