require 'rails_helper'

RSpec.describe Receivables::CreateFromAppointmentService do
  let(:account) { create(:account, erp_enabled: true) }
  let(:unit) { create(:clinic_unit, account: account) }
  let(:contact) { create(:contact, account: account, name: 'Maria Souza') }
  let(:insurer) { create(:clinic_insurer, clinic_unit: unit, name: 'Unimed', payment_term_days: 45) }

  def attended_appointment(attended_at: Time.zone.local(2026, 12, 10, 10), **procedure)
    appointment = create(:appointment, account: account, contact: contact, conversation: nil, clinic_unit: unit, status: :attended,
                                       attended_at: attended_at, scheduled_for: attended_at)
    appointment.procedures.create!(account: account, procedure_name: 'Consulta', amount_cents: 30_000, payer_kind: 'particular', **procedure)
    appointment
  end

  it 'charges the patient the expected price of a private appointment, due on the day' do
    appointment = attended_appointment
    described_class.new(appointment: appointment).perform

    invoice = account.clinic_invoices.last
    expect(invoice).to have_attributes(payer_kind: 'patient', patient: contact.reload.patient, source: appointment, total_cents: 30_000)
    expect(invoice.installments.map { |i| [i.due_on, i.amount_cents] }).to eq([[Date.new(2026, 12, 10), 30_000]])
    expect(invoice.items.first.description).to eq('Consulta')
  end

  it 'does not charge twice for the same appointment' do
    appointment = attended_appointment
    2.times { described_class.new(appointment: appointment).perform }

    expect(account.clinic_invoices.count).to eq(1)
  end

  it 'adds the insurance appointments of the month to one invoice of the insurer, due after its payment term' do
    2.times do |day|
      described_class.new(appointment: attended_appointment(attended_at: Time.zone.local(2026, 12, 3 + day, 9), payer_kind: 'insurance',
                                                            clinic_insurer: insurer)).perform
    end
    described_class.new(appointment: attended_appointment(attended_at: Time.zone.local(2027, 1, 5, 9), payer_kind: 'insurance',
                                                          clinic_insurer: insurer)).perform

    december, january = account.clinic_invoices.order(:competence_month).to_a
    expect(december).to have_attributes(payer_kind: 'insurer', clinic_insurer: insurer, competence_month: Date.new(2026, 12, 1), total_cents: 60_000)
    expect(december.items.count).to eq(2)
    expect(december.installments.sole).to have_attributes(due_on: Date.new(2026, 12, 31) + 45.days, amount_cents: 60_000)
    expect(january.total_cents).to eq(30_000)
  end

  it 'is called when the Agenda marks the appointment attended' do
    appointment = attended_appointment
    appointment.update!(status: :confirmed, attended_at: nil)

    Agenda::StatusChangeService.new(appointment: appointment, action: 'attend').perform

    expect(account.clinic_invoices.sole.total_cents).to eq(30_000)
  end
end
