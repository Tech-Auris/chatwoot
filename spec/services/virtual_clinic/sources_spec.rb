require 'rails_helper'

RSpec.describe VirtualClinic::Sources do
  let(:today) { Date.new(2026, 12, 18) }

  it 'shows the period of each tool, defaults included, and skips tools that are not data' do
    calls = [{ name: 'funil_resumo', arguments: { 'desde' => '2026-12-01', 'ate' => '2026-12-07' } },
             { name: 'resumo_periodo', arguments: {} },
             { name: 'atendimento_agora', arguments: {} },
             { name: 'lembrar', arguments: { 'texto' => 'x' } },
             { name: 'funil_resumo', arguments: { 'desde' => '2026-12-01', 'ate' => '2026-12-07' } }]

    items = described_class.build(calls, period_tools: %w[funil_resumo resumo_periodo], today: today)

    expect(items).to eq([{ 'tool' => 'funil_resumo', 'from' => '2026-12-01', 'to' => '2026-12-07' },
                         { 'tool' => 'resumo_periodo', 'from' => '2026-12-11', 'to' => '2026-12-18' },
                         { 'tool' => 'atendimento_agora' }])
  end

  it 'ignores a date the model wrote wrong' do
    items = described_class.build([{ name: 'funil_resumo', arguments: { 'desde' => 'ontem' } }], period_tools: %w[funil_resumo], today: today)

    expect(items.first['from']).to eq('2026-12-11')
  end
end
