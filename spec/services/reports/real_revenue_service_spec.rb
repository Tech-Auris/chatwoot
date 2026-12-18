require 'rails_helper'

RSpec.describe Reports::RealRevenueService do
  let(:range) { 1.week.ago..Time.current }
  let(:service) { described_class.new(account: account, range: range) }

  context 'when the account has the Financeiro (Padrão plan)' do
    let(:account) { create(:account, erp_enabled: true) }
    let(:unit) { create(:clinic_unit, account: account) }
    let(:conversation) { create(:conversation, account: account) }

    def attended_appointment(conversation, **procedure)
      appointment = create(:appointment, account: account, conversation: conversation, contact: conversation.contact, clinic_unit: unit,
                                         status: :attended, attended_at: Time.current)
      appointment.procedures.create!(account: account, procedure_name: 'Consulta', amount_cents: 30_000, payer_kind: 'particular', **procedure)
      Receivables::CreateFromAppointmentService.new(appointment: appointment).perform
      appointment
    end

    def pay(invoice, amount, paid_on: Date.current)
      Receivables::RegisterPaymentService.new(installment: invoice.installments.first, params: { amount_cents: amount, payment_method: 'pix',
                                                                                                 paid_on: paid_on }).perform
    end

    it 'sums the payments of the period of the invoices born from the conversation appointment' do
      appointment = attended_appointment(conversation)
      invoice = account.clinic_invoices.find_by(source: appointment)
      pay(invoice, 10_000)
      pay(invoice, 5_000, paid_on: 1.month.ago.to_date)

      expect(service.by_conversation).to eq(conversation.id => 10_000)
    end

    it 'does not count a refunded payment' do
      invoice = account.clinic_invoices.find_by(source: attended_appointment(conversation))
      payment = pay(invoice, 30_000)
      Receivables::CancelPaymentService.new(payment: payment, reason: 'Estorno').perform

      expect(service.by_conversation).to eq({})
    end

    it 'counts the payments of a proposal for its conversation' do
      quote = create(:quote, account: account, clinic_unit: unit, conversation: conversation)
      invoice = Receivables::CreateFromQuoteService.new(quote: quote, installments: [{ number: 1, due_on: Date.current, amount_cents: 30_000 }])
                                                   .perform
      pay(invoice, 30_000)

      expect(service.by_conversation).to eq(conversation.id => 30_000)
    end

    it 'splits the payment of an insurer invoice among its attendances by amount' do
      insurer = create(:clinic_insurer, clinic_unit: unit, name: 'Unimed')
      other = create(:conversation, account: account)
      attended_appointment(conversation, payer_kind: 'insurance', clinic_insurer: insurer, amount_cents: 30_000)
      attended_appointment(other, payer_kind: 'insurance', clinic_insurer: insurer, amount_cents: 10_000)
      pay(account.clinic_invoices.find_by(clinic_insurer: insurer), 20_000)

      expect(service.by_conversation).to eq(conversation.id => 15_000, other.id => 5_000)
    end
  end

  context 'when the clinic uses an external ERP' do
    let(:account) { create(:account) }

    it 'sums the amount_paid of the appointments attended in the period' do
      appointment = create(:appointment, account: account, status: :attended, attended_at: 1.day.ago)
      appointment.procedures.create!(account: account, procedure_name: 'Botox', amount_paid_cents: 120_000)
      appointment.procedures.create!(account: account, procedure_name: 'Retorno')
      old = create(:appointment, account: account, status: :attended, attended_at: 1.month.ago)
      old.procedures.create!(account: account, procedure_name: 'Botox', amount_paid_cents: 50_000)

      expect(service.by_conversation).to eq(appointment.conversation_id => 120_000)
    end
  end
end
