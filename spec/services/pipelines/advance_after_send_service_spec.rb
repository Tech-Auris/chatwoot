require 'rails_helper'

RSpec.describe Pipelines::AdvanceAfterSendService do
  let(:pipeline) { create(:pipeline) }
  let(:acompanhamento) { pipeline.stages.find_by(name: 'Acompanhamento') }
  let(:retorno) { pipeline.stages.find_by(name: 'Retorno') }
  let(:entry) { create(:pipeline_entry, pipeline: pipeline, stage: acompanhamento) }

  it 'moves the pass from the stage to the next open stage' do
    described_class.new(stage: acompanhamento, contact: entry.contact).perform

    expect(entry.reload.stage).to eq(retorno)
  end

  it 'leaves a contact that something else already moved' do
    entry.update!(stage: pipeline.stages.won.first, closed_at: Time.current)

    described_class.new(stage: acompanhamento, contact: entry.contact).perform

    expect(entry.reload.stage).to be_won
    expect(entry.events).to be_empty
  end
end
