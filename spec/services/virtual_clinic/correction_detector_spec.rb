require 'rails_helper'

RSpec.describe VirtualClinic::CorrectionDetector do
  let(:account) { create(:account) }
  let(:chat) { double('chat') } # rubocop:disable RSpec/VerifiedDoubles

  before do
    allow(Integrations::Openai::KeyValidator).to receive(:valid?).and_return(true)
    create(:integrations_hook, :openai, account: account, settings: { 'api_key' => 'clinic-key' })
    allow(Llm::Config).to receive(:with_api_key).with('clinic-key').and_yield(double(chat: chat)) # rubocop:disable RSpec/VerifiedDoubles
    allow(chat).to receive(:with_instructions).and_return(chat)
  end

  it 'only looks at messages that sound like a correction' do
    expect(described_class.candidate?('Não é assim, prefiro em tópicos')).to be(true)
    expect(described_class.candidate?('Quantos leads entraram hoje?')).to be(false)
  end

  it 'reads the rule the model found' do
    allow(chat).to receive(:ask).and_return(double(content: '{"correcao": true, "tipo": "preferencia", "regra": "Responda em tópicos."}')) # rubocop:disable RSpec/VerifiedDoubles

    expect(described_class.new(account).detect(previous: 'x', correction: 'prefiro tópicos')).to eq(kind: 'preferencia', rule: 'Responda em tópicos.')
  end

  it 'finds nothing when the model says no or answers garbage' do
    allow(chat).to receive(:ask).and_return(double(content: '{"correcao": false}'), double(content: 'oops')) # rubocop:disable RSpec/VerifiedDoubles
    detector = described_class.new(account)

    expect(detector.detect(previous: 'x', correction: 'y')).to be_nil
    expect(detector.detect(previous: 'x', correction: 'y')).to be_nil
  end
end
