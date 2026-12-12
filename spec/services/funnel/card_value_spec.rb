require 'rails_helper'

RSpec.describe Funnel::CardValue do
  let(:account) { create(:account, average_ticket: 300, revenue_tracking_enabled: true, revenue_estimate_enabled: true) }
  let(:conversation) { create(:conversation, account: account) }
  let!(:qualifying) { create(:funnel_stage, name: 'Em Qualificação', position: 1) }
  let!(:booked) { create(:funnel_stage, name: 'Agendado', position: 3) }
  let!(:attended_stage) { create(:funnel_stage, name: 'Comparecimento (ganho)', position: 7, closed: true) }

  def value(stage)
    described_class.new(account: account, stage: stage, appointments: conversation.appointments.reload.to_a).to_h
  end

  it 'estimates the stages before the booking with the average ticket' do
    expect(value(qualifying)).to eq(amount_cents: 30_000, kind: 'estimated', expected_cents: nil)
  end

  it 'shows no estimate before the booking when "Valor estimado" is off' do
    account.update!(revenue_estimate_enabled: false)

    expect(value(qualifying)).to be_nil
  end

  it 'shows the expected value of the appointment from the booking on' do
    create(:appointment, account: account, conversation: conversation, expected_amount_cents: 120_000)

    expect(value(booked)).to eq(amount_cents: 120_000, kind: 'expected', expected_cents: 120_000)
  end

  it 'shows the realized value of the attended appointment, with the expected one below' do
    create(:appointment, account: account, conversation: conversation, status: :attended,
                         expected_amount_cents: 120_000, realized_amount_cents: 150_000)

    expect(value(attended_stage)).to eq(amount_cents: 150_000, kind: 'realized', expected_cents: 120_000)
  end

  it 'falls back to the expected value when the attendance has no realized value' do
    create(:appointment, account: account, conversation: conversation, status: :attended, expected_amount_cents: 120_000)

    expect(value(attended_stage)).to include(amount_cents: 120_000, kind: 'realized')
  end

  it 'estimates a card without any value with the average ticket, even with "Valor estimado" off' do
    account.update!(revenue_estimate_enabled: false)

    expect(value(booked)).to eq(amount_cents: 30_000, kind: 'estimated', expected_cents: nil)
  end

  it 'shows nothing when the account does not calculate revenue' do
    account.update!(revenue_tracking_enabled: false)

    expect(value(booked)).to be_nil
  end
end
