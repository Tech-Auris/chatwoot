require 'rails_helper'

RSpec.describe Sales::ConvertQuoteService do
  let(:quote) do
    create(:sales_quote, prospect_name: 'Felicia Macedo', company_name: 'Clínica Cinco',
                         prospect_email: 'contato@clinicacinco.com.br', stripe_customer_id: 'cus_1', status: :paid)
  end

  it 'calls the account webhook once, not again when the payment is confirmed twice' do
    expect { described_class.new(quote: quote).perform }.to have_enqueued_job(Sales::AccountCreatedWebhookJob).with(quote.id)
    expect { described_class.new(quote: quote.reload).perform }.not_to have_enqueued_job(Sales::AccountCreatedWebhookJob)
  end

  it 'reports the sale to Meta once, not again when the payment is confirmed twice' do
    expect { described_class.new(quote: quote).perform }.to have_enqueued_job(Sales::MetaPurchaseJob)
    expect { described_class.new(quote: quote.reload).perform }.not_to have_enqueued_job(Sales::MetaPurchaseJob)
  end

  it 'records the recurring lines of the proposal as the subscription of the account' do
    quote.update!(billing_cycle: :annual, payment_method: :pix)
    create(:sales_quote_item, sales_quote: quote, name: 'Plano Auris', unit_amount: 972_000, recurring_interval: 'year')
    create(:sales_quote_item, sales_quote: quote, name: 'Implantação', unit_amount: 150_000, recurring_interval: nil)

    subscription = described_class.new(quote: quote).perform.account.account_subscription

    expect(subscription).to have_attributes(billing_cycle: 'annual', payment_method: 'pix', cycle_started_on: Date.current)
    expect(subscription.items.pluck(:name, :unit_amount)).to eq([['Plano Auris', 972_000]])
  end

  it 'creates the account named after the clinic' do
    result = described_class.new(quote: quote).perform

    expect(result.created).to be true
    expect(result.account.name).to eq('Clínica Cinco')
  end

  it 'links the proposal, the account and the Stripe customer' do
    account = described_class.new(quote: quote).perform.account

    expect(quote.reload).to have_attributes(status: 'converted', account_id: account.id)
    expect(account.reload.stripe_customer_id).to eq('cus_1')
  end

  it 'records the customer as who answers for the clinic' do
    quote.update!(prospect_phone: '+5511988887777')
    account = described_class.new(quote: quote).perform.account.reload

    expect(account).to have_attributes(name_owner: 'Felicia Macedo', phone_contact: '+5511988887777',
                                       email_contact: 'contato@clinicacinco.com.br')
  end

  it 'copies the billing contact confirmed on the contract onto the account' do
    create(:sales_contract, sales_quote: quote, data: { 'financeiro_nome' => 'Roberto Lima', 'financeiro_whatsapp' => '11912345678',
                                                        'financeiro_email' => 'financeiro@clinica.com.br' })

    account = described_class.new(quote: quote).perform.account.reload

    expect(account).to have_attributes(billing_contact_name: 'Roberto Lima', billing_contact_phone: '11912345678',
                                       billing_contact_email: 'financeiro@clinica.com.br')
  end

  it 'gives the payer a login on the new account' do
    account = described_class.new(quote: quote).perform.account

    expect(account.users.pluck(:email)).to include('contato@clinicacinco.com.br')
  end

  it 'sets the account up in Portuguese, on Brasília time, with the funnel on and without the sign-up questionnaire' do
    account = described_class.new(quote: quote).perform.account.reload

    expect(account.locale).to eq('pt_BR')
    expect(account.reporting_timezone).to eq('America/Sao_Paulo')
    expect(account.funnel_enabled).to be(true)
    expect(account.custom_attributes).not_to have_key('onboarding_step')
  end

  it 'starts the AI setup at its defaults, answering audio with audio and with the default escalation message' do
    account = described_class.new(quote: quote).perform.account.reload

    expect(account.ai_config).to eq(Account::AI_CONFIG_FIELDS.keys.index_with { nil }.merge(
                                      'flag_audio_on_off' => true,
                                      'mensagem_de_escala_para_o_usuario' => Account::DEFAULT_ESCALATION_MESSAGE
                                    ))
  end

  it 'starts the account with the new-account defaults: integration GUID, dynamic special scenarios and the default follow-up' do
    account = described_class.new(quote: quote).perform.account.reload

    expect(account.guid).to match(/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/)
    expect(account.allow_dynamic_special_scenario).to be(true)
    expect(account.follow_up).to eq(
      'steps' => [240, 480, 720],
      'end_flow' => { 'enabled' => true, 'wait_minutes' => 1440, 'summary_message' => '@resumo@', 'escalation_message' => nil }
    )
  end

  it 'makes the customer a manager and the Auris user the administrator' do
    tech = create(:user)
    InstallationConfig.where(name: 'COMMERCIAL_ACCOUNT_ADMIN_USER_ID').first_or_create!(value: tech.id.to_s, locked: false)
                      .update!(value: tech.id.to_s)
    GlobalConfig.clear_cache

    account = described_class.new(quote: quote).perform.account

    roles = account.account_users.includes(:user).to_h { |account_user| [account_user.user.email, account_user.role] }
    expect(roles).to eq('contato@clinicacinco.com.br' => 'manager', tech.email => 'administrator')
  end

  it 'also adds the AI user as an administrator' do
    tech = create(:user)
    ai_user = create(:user)
    { 'COMMERCIAL_ACCOUNT_ADMIN_USER_ID' => tech.id, 'SECRETARY_AI_USER_ID' => ai_user.id }.each do |name, id|
      InstallationConfig.where(name: name).first_or_create!(value: id.to_s, locked: false).update!(value: id.to_s)
    end
    GlobalConfig.clear_cache

    account = described_class.new(quote: quote).perform.account

    roles = account.account_users.includes(:user).to_h { |account_user| [account_user.user.email, account_user.role] }
    expect(roles).to eq('contato@clinicacinco.com.br' => 'manager', tech.email => 'administrator', ai_user.email => 'administrator')
  end

  # Stripe retries webhooks, so this runs more than once for the same sale.
  it 'does not create a second account when it runs again' do
    first = described_class.new(quote: quote).perform

    second = described_class.new(quote: quote.reload).perform

    expect(second.created).to be false
    expect(second.account.id).to eq(first.account.id)
    expect(Account.count).to eq(1)
  end

  # A second sale to the same person, or a customer who already has a login,
  # must not fail on a duplicate e-mail.
  it 'joins an existing user to the new account instead of failing' do
    existing = create(:user, email: 'contato@clinicacinco.com.br')

    account = described_class.new(quote: quote).perform.account

    expect(account.users).to include(existing)
    expect(User.where(email: 'contato@clinicacinco.com.br').count).to eq(1)
  end

  # The clinic is what the team calls the customer; the contact's own name is
  # only the fallback, for a sale converted before the form was filled.
  it 'falls back to the contact name when no clinic is known yet' do
    quote.update!(company_name: nil)

    expect(described_class.new(quote: quote).perform.account.name).to eq('Felicia Macedo')
  end

  it 'falls back to a name of its own when the proposal has neither' do
    quote.update!(company_name: nil, prospect_name: nil)

    expect(described_class.new(quote: quote).perform.account.name).to eq("Conta #{quote.id}")
  end
end
