require 'rails_helper'

RSpec.describe Flows::OptionMatcher do
  let(:matcher) do
    described_class.new([{ 'id' => 'a', 'title' => 'Agendar consulta' },
                         { 'id' => 'b', 'title' => 'Valores e convênios', 'aliases' => ['convênio'] }])
  end

  it 'recognizes number, title and aliases ignoring case and accents' do
    expect(matcher.match('2')['id']).to eq('b')
    expect(matcher.match('1.')['id']).to eq('a')
    expect(matcher.match('opção 2')['id']).to eq('b')
    expect(matcher.match('  agendar CONSULTA ')['id']).to eq('a')
    expect(matcher.match('qual o convenio?')['id']).to eq('b')
    expect(matcher.match('9')).to be_nil
    expect(matcher.match('bom dia')).to be_nil
  end
end
