require 'rails_helper'

describe Whatsapp::TemplateVariables do
  let(:template) do
    { 'components' => [
      { 'type' => 'HEADER', 'format' => 'TEXT', 'text' => 'Consulta {{1}}' },
      { 'type' => 'BODY', 'text' => 'Olá {{1}}, sua consulta é {{2}}. {{1}}' },
      { 'type' => 'FOOTER', 'text' => 'Rodapé {{9}}' },
      { 'type' => 'BUTTONS', 'buttons' => [{ 'type' => 'URL', 'url' => 'https://x.com/{{1}}' }] }
    ] }
  end

  describe '.declared' do
    it 'lists the body and text header variables only' do
      expect(described_class.declared(template)).to eq('header' => ['1'], 'body' => %w[1 2])
    end

    it 'is empty without a template' do
      expect(described_class.declared(nil)).to eq({})
    end
  end

  describe '.blank' do
    it 'returns the declared variables that are missing, empty or only spaces' do
      params = { 'header' => { '1' => 'hoje' }, 'body' => { '1' => ' ' } }

      expect(described_class.blank(template, params)).to eq(%w[1 2])
    end

    it 'ignores values the template does not declare' do
      params = { 'header' => { '1' => 'hoje' }, 'body' => { '1' => 'Ana', '2' => 'amanhã', '3' => '' } }

      expect(described_class.blank(template, params)).to be_empty
    end
  end
end
