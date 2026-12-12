require 'rails_helper'

RSpec.describe SecretaryConfirmation do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }

  def guided(attributes = {})
    described_class.new({ account: account, versao_workflow: '5.1', inbox_id: inbox.id.to_s, message: 'Olá {{nome}}' }.merge(attributes))
                   .tap { |confirmation| confirmation.guided_form = true }
  end

  def errors_for(confirmation, attribute)
    confirmation.tap(&:valid?).errors.details[attribute]
  end

  describe 'the Super Admin form validations' do
    it 'accepts a row with a listed version, an inbox of the account and known variables' do
      expect(guided(message: 'Olá {{ nome }}, {{dia}} às {{hora}} com {{profissional}} ({{procedimento}})')).to be_valid
    end

    it 'stores V2 as NULL' do
      confirmation = guided(versao_workflow: '')

      expect(confirmation).to be_valid
      expect(confirmation.versao_workflow).to be_nil
    end

    it 'refuses a version out of the list' do
      confirmation = guided(versao_workflow: '51')

      expect(confirmation).not_to be_valid
      expect(confirmation.errors.details[:versao_workflow]).to include(include(error: :inclusion))
    end

    it 'requires an inbox of the account' do
      expect(errors_for(guided(inbox_id: ''), :inbox_id)).to include(include(error: :blank))
      expect(errors_for(guided(inbox_id: create(:inbox).id.to_s), :inbox_id)).to include(include(error: :not_in_account))
    end

    it 'refuses an unknown variable, suggesting the closest one' do
      confirmation = guided(message_2h: 'Com {{profisional}} e {{xyz}}')

      expect(confirmation).not_to be_valid
      expect(confirmation.errors[:message_2h]).to contain_exactly(
        'usa a variável desconhecida {{profisional}}. Você quis dizer {{profissional}}?',
        'usa a variável desconhecida {{xyz}}'
      )
    end

    it 'requires at least one reminder' do
      confirmation = guided(message: '', message_2h: '  ')

      expect(confirmation).not_to be_valid
      expect(confirmation.errors.details[:base]).to include(include(error: :no_template))
    end

    it 'saves a legacy row when only another field changes' do
      legacy = create(:secretary_confirmation, account: account, versao_workflow: '2', inbox_id: '999999', message: 'Oi {{paciente}}')
      legacy.guided_form = true

      expect(legacy.update(calendar_id: 'nova-agenda')).to be(true)

      legacy.message = 'Oi {{paciente}}, até já'
      expect(legacy).not_to be_valid
      expect(legacy.errors.attribute_names).to eq([:message])
    end
  end

  it 'keeps rows created outside the Super Admin form, such as the Supabase import, unchecked' do
    expect(described_class.new(account: account, versao_workflow: '5.1', inbox_id: '243', message: '{{paciente}}')).to be_valid
  end
end
