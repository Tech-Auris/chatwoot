require 'rails_helper'

RSpec.describe Flows::AnswerValidator do
  def check(validation, text) = described_class.new(validation: validation).call(text)

  it 'validates names, documents and numbers' do
    expect(check('full_name', 'Ana')).to be_nil
    expect(check('full_name', 'Ana Souza')).to eq('Ana Souza')
    expect(check('cpf', '529.982.247-25')).to eq('52998224725')
    expect(check('cpf', '529.982.247-24')).to be_nil
    expect(check('number', '1.500,00')).to eq(1500)
    expect(check('email', 'ana@clinica.com')).to eq('ana@clinica.com')
  end

  it 'validates contact data, dates, yes/no and lists' do
    expect(check('phone', '(11) 98765-4321')).to eq('+5511987654321')
    expect(check('date', '05/03/2026')).to eq('2026-03-05')
    expect(check('boolean', 'Não')).to be(false)
    expect(check('boolean', 'talvez')).to be_nil
    expect(described_class.new(validation: 'list', list_values: %w[Unimed Bradesco]).call('2')).to eq('Bradesco')
  end
end
