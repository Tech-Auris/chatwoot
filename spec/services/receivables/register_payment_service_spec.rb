require 'rails_helper'

RSpec.describe Receivables::RegisterPaymentService do
  let(:account) { create(:account, erp_enabled: true) }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:user) { create(:user, account: account) }
  let(:appointment) do
    create(:appointment, account: account, conversation: nil, contact: create(:contact, account: account), clinic_unit: unit,
                         status: :attended, attended_at: Time.current)
  end
  let(:procedure) { appointment.procedures.create!(account: account, procedure_name: 'Consulta', amount_cents: 30_000, payer_kind: 'particular') }
  let(:invoice) do
    procedure
    Receivables::CreateFromAppointmentService.new(appointment: appointment).perform
    account.clinic_invoices.sole
  end
  let(:installment) { invoice.installments.sole }

  def pay(amount, method = 'pix')
    Receivables::RegisterPaymentService.new(installment: installment.reload, params: { amount_cents: amount, payment_method: method },
                                            user: user).perform
  end

  it 'leaves the installment partially paid until it is paid off, and fills amount_paid_cents' do
    pay(10_000)
    expect(installment.reload).to have_attributes(status: 'partially_paid', paid_cents: 10_000)
    expect(invoice.reload).to be_partially_paid
    expect(procedure.reload.amount_paid_cents).to eq(10_000)

    pay(20_000, 'card')
    expect(installment.reload).to be_paid
    expect(invoice.reload).to be_paid
    expect(procedure.reload.amount_paid_cents).to eq(30_000)
  end

  it 'refuses more than what is left' do
    expect { pay(30_001) }.to raise_error(ClinicInvoice::InvalidOperation)
  end

  it 'refunds a payment with a reason, keeping the record' do
    payment = pay(30_000)

    expect { Receivables::CancelPaymentService.new(payment: payment, reason: '').perform }.to raise_error(ClinicInvoice::InvalidOperation)
    Receivables::CancelPaymentService.new(payment: payment, reason: 'Cartão recusado', user: user).perform

    expect(payment.reload).to have_attributes(cancel_reason: 'Cartão recusado', canceled_by: user)
    expect(installment.reload).to have_attributes(status: 'open', paid_cents: 0)
    expect(invoice.reload).to be_open
    expect(procedure.reload.amount_paid_cents).to eq(0)
  end

  it 'cancels an invoice only with a reason and without active payments' do
    payment = pay(5_000)
    expect { invoice.cancel!(reason: 'Atendimento cancelado', user: user) }.to raise_error(ClinicInvoice::InvalidOperation)

    Receivables::CancelPaymentService.new(payment: payment, reason: 'Erro', user: user).perform
    expect { invoice.reload.cancel!(reason: '', user: user) }.to raise_error(ClinicInvoice::InvalidOperation)
    invoice.cancel!(reason: 'Atendimento cancelado', user: user)

    expect(invoice.reload).to have_attributes(status: 'canceled', cancel_reason: 'Atendimento cancelado')
    expect(installment.reload).to be_canceled
    expect(account.clinic_invoices.count).to eq(1)
  end

  it 'computes overdue from the due date instead of storing it' do
    installment.update!(due_on: Date.yesterday)

    expect(installment.display_status).to eq('overdue')
    expect(installment.status).to eq('open')
    pay(30_000)
    expect(installment.reload.display_status).to eq('paid')
  end
end
