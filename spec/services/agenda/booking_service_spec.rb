require 'rails_helper'

RSpec.describe Agenda::BookingService do
  let(:account) { create(:account, erp_enabled: true) }
  let(:user) { create(:user, account: account) }
  let(:unit) { create(:clinic_unit, account: account, insurance_acceptance: 'listed') }
  let(:professional) { create(:professional, account: account, name: 'Dra. Ana') }
  let!(:link) { create(:professional_unit, professional: professional, clinic_unit: unit) }
  let(:procedure) do
    create(:clinic_procedure, clinic_unit: unit, name: 'Consulta', duration_minutes: 40, price_state: 'amount', base_price_cents: 30_000)
  end
  let(:contact) { create(:contact, account: account) }
  let(:zone) { Time.find_zone('America/Sao_Paulo') }
  let(:params) do
    { contact_id: contact.id, professional_id: professional.id, clinic_unit_id: unit.id, starts_at: '2026-12-21T09:00:00-03:00',
      procedures: [{ clinic_procedure_id: procedure.id }] }
  end

  before do
    travel_to Time.zone.parse('2026-12-18 12:00:00 UTC')
    link.schedules.create!(weekday: 1, starts_at: '08:00', ends_at: '12:00')
  end

  def book(attributes = params, **)
    described_class.new(account: account, params: attributes, user: user, **).perform
  end

  it 'books without a conversation, with the end from the duration and the price from the procedure' do
    appointment = book

    expect(appointment).to be_persisted
    expect(appointment.conversation).to be_nil
    expect(appointment).to have_attributes(status: 'scheduled', created_via: 'reception', scheduled_for: zone.parse('2026-12-21 09:00'),
                                           ends_at: zone.parse('2026-12-21 09:40'), expected_amount_cents: 30_000,
                                           professional_external_id: professional.id.to_s, professional_name: 'Dra. Ana',
                                           procedure_external_id: procedure.id.to_s, procedure_name: 'Consulta')
    expect(appointment.procedures.sole).to have_attributes(clinic_procedure_id: procedure.id, payer_kind: 'particular', amount_cents: 30_000)
  end

  it "prices an insurance item with the professional's line for the insurer" do
    insurer = create(:clinic_insurer, clinic_unit: unit)
    link.prices.create!(clinic_procedure: procedure, clinic_insurer: insurer, price_state: 'copay', amount_cents: 5_000)

    appointment = book(params.merge(procedures: [{ clinic_procedure_id: procedure.id, clinic_insurer_id: insurer.id }]))

    expect(appointment.procedures.sole).to have_attributes(payer_kind: 'insurance', clinic_insurer_id: insurer.id, amount_cents: 5_000)
    expect(appointment.expected_amount_cents).to eq(5_000)
  end

  it 'refuses a time taken by another open appointment of the professional, unless it is a walk-in' do
    book

    expect { book(params.merge(starts_at: '2026-12-21T09:30:00-03:00')) }
      .to raise_error(described_class::Refused) { |error| expect(error.code).to eq(:conflict) }
    expect(book(params.merge(starts_at: '2026-12-21T09:30:00-03:00', walk_in: true))).to be_walk_in
  end

  it 'refuses a time outside the schedule or blocked, unless it is a walk-in' do
    expect { book(params.merge(starts_at: '2026-12-21T11:40:00-03:00')) }
      .to raise_error(described_class::Refused) { |error| expect(error.code).to eq(:outside_schedule) }

    ScheduleBlock.create!(account: account, clinic_unit: unit, starts_at: zone.parse('2026-12-21 08:00'), ends_at: zone.parse('2026-12-21 10:00'))
    expect { book }.to raise_error(described_class::Refused) { |error| expect(error.code).to eq(:blocked) }
    expect(book(params.merge(walk_in: true))).to be_persisted
  end

  it 'refuses a time without the offset' do
    expect { book(params.merge(starts_at: '2026-12-21T09:00:00')) }.to raise_error(Agenda::TimeParam::Invalid, /offset/)
  end

  it 'locks the professional so two bookings of the same time never pass together' do
    allow(Professional).to receive(:lock).and_call_original

    book

    expect(Professional).to have_received(:lock)
    expect { book }.to raise_error(described_class::Refused)
    expect(account.appointments.count).to eq(1)
  end

  it 'refuses a professional who does not work in the unit' do
    other_unit = create(:clinic_unit, account: account)

    expect { book(params.merge(clinic_unit_id: other_unit.id)) }
      .to raise_error(described_class::Refused) { |error| expect(error.code).to eq(:professional_not_in_unit) }
  end

  it 'gives a patient without a contact one and books for it' do
    patient = create(:patient, account: account, full_name: 'Maria', phone_number: '+5511999990000')

    appointment = book(params.except(:contact_id).merge(patient_id: patient.id))

    expect(appointment.contact).to have_attributes(name: 'Maria', phone_number: '+5511999990000')
    expect(patient.reload.contact).to eq(appointment.contact)
  end

  context 'with a conversation' do
    let(:conversation) { create(:conversation, account: account) }

    before { create(:funnel_stage, name: 'Agendado') && create(:funnel_stage, name: 'Reagendado') }

    it 'books for its contact and moves it to "Agendado"' do
      appointment = book(params.except(:contact_id).merge(conversation_display_id: conversation.display_id, created_via: 'ai'))

      expect(appointment).to have_attributes(conversation: conversation, contact: conversation.contact, created_via: 'ai')
      expect(conversation.reload.funnel_stage.name).to eq('Agendado')
    end

    it 'reschedules with the new time and moves it to "Reagendado"' do
      appointment = book(params.except(:contact_id).merge(conversation_display_id: conversation.display_id))

      book({ starts_at: '2026-12-21T10:00:00-03:00' }, appointment: appointment, reschedule: true)

      expect(appointment.reload).to have_attributes(status: 'rescheduled', scheduled_for: zone.parse('2026-12-21 10:00'),
                                                    ends_at: zone.parse('2026-12-21 10:40'))
      expect(conversation.reload.funnel_stage.name).to eq('Reagendado')
    end
  end

  it 'edits the notes of a past appointment without checking the time again' do
    appointment = book
    link.schedules.destroy_all

    book({ notes: 'Trazer exames' }, appointment: appointment)

    expect(appointment.reload.notes).to eq('Trazer exames')
  end

  it 'answers an overlap caught only by the database as a conflict' do
    book
    allow_any_instance_of(Agenda::Availability).to receive(:problem).and_return(nil) # rubocop:disable RSpec/AnyInstance

    expect { book(params.merge(starts_at: '2026-12-21T09:20:00-03:00')) }
      .to raise_error(described_class::Refused) { |error| expect(error.code).to eq(:conflict) }
  end
end
