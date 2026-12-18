require 'rake'
require 'rails_helper'

RSpec.describe Rake::Task do
  subject(:task) { described_class['clinic:rebuild_search_index'] }

  before do
    Rails.application.load_tasks if described_class.tasks.empty?
    task.reenable
  end

  it "rebuilds the account's clinic search index" do
    unit = create(:clinic_unit, name: 'Centro')
    ClinicSearchEntry.delete_all

    with_modified_env ACCOUNT_ID: unit.account_id.to_s do
      expect { task.invoke }.to output(/account #{unit.account_id}: 1 entries/).to_stdout
    end
    expect(ClinicSearchEntry.where(account_id: unit.account_id).pluck(:titulo)).to eq(['Centro'])
  end
end
