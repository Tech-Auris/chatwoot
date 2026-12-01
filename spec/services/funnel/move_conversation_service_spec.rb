require 'rails_helper'

RSpec.describe Funnel::MoveConversationService do
  let(:account) { create(:account, funnel_enabled: true) }
  let(:user) { create(:user, account: account) }
  let(:conversation) { create(:conversation, account: account) }
  let!(:stage) { create(:funnel_stage, name: 'Em Qualificação') }

  def move(**)
    described_class.new(account: account, conversation_display_id: conversation.display_id, user: user, **).perform
  end

  # The kanban has always moved by name; the conversation header points at the
  # id, which survives a stage being renamed mid-flight.
  it 'moves the conversation by stage id' do
    result = move(target_stage_id: stage.id)

    expect(conversation.reload.funnel_stage).to eq(stage)
    expect(result.new_stage).to eq('Em Qualificação')
  end

  it 'still moves the conversation by stage name' do
    move(target_stage_name: 'Em Qualificação')

    expect(conversation.reload.funnel_stage).to eq(stage)
  end

  it 'prefers the id when both are given' do
    other = create(:funnel_stage, name: 'Agendado')

    move(target_stage_id: other.id, target_stage_name: 'Em Qualificação')

    expect(conversation.reload.funnel_stage).to eq(other)
  end

  it 'refuses a move with no destination at all' do
    expect { move }.to raise_error(ArgumentError, /etapa de destino/)
  end

  it 'refuses an id that is not an active stage' do
    inactive = create(:funnel_stage, name: 'Desativada', active: false)

    expect { move(target_stage_id: inactive.id) }.to raise_error(ArgumentError, /is not active/)
  end

  # A stage that demands a reason must not be reachable without one, whichever
  # handle the caller used.
  it 'refuses a stage that requires a loss reason when none is given' do
    lost = create(:funnel_stage, name: 'Perdido', requires_loss_reason: true)

    expect { move(target_stage_id: lost.id) }.to raise_error(ArgumentError, /requires a loss_reason_id/)
  end

  it 'accepts the stage that requires a reason once the reason comes along' do
    lost = create(:funnel_stage, name: 'Perdido', requires_loss_reason: true)
    reason = create(:loss_reason)

    move(target_stage_id: lost.id, loss_reason_id: reason.id)

    expect(conversation.reload.funnel_stage).to eq(lost)
    expect(conversation.loss_reason).to eq(reason)
  end

  # Rules read the reason off the conversation; once it leaves the lost stage
  # the old reason must not keep matching them.
  it 'clears the loss reason when the conversation leaves the lost stage' do
    lost = create(:funnel_stage, name: 'Perdido', requires_loss_reason: true)
    move(target_stage_id: lost.id, loss_reason_id: create(:loss_reason).id)

    move(target_stage_id: stage.id)

    expect(conversation.reload.loss_reason).to be_nil
  end

  # Fase 2 · PR B: moving into a stage fires the marketing-conversion trigger
  # with the destination stage id. The service takes it from there — provider
  # gating, event matching, dispatch. Wiring test is deliberately narrow: we
  # only assert the trigger service was called with the right args.
  it 'fires the marketing conversion trigger for the target stage' do
    trigger = instance_double(Marketing::TriggerConversionEventsService, perform: nil)
    allow(Marketing::TriggerConversionEventsService).to receive(:new).and_return(trigger)

    move(target_stage_id: stage.id)

    expect(Marketing::TriggerConversionEventsService).to have_received(:new).with(
      conversation: conversation,
      trigger_type: 'funnel_stage_reached',
      trigger_config: { 'funnel_stage_id' => stage.id }
    )
    expect(trigger).to have_received(:perform)
  end

  describe 'appointment of the stage change' do
    let!(:attended_stage) { create(:funnel_stage, name: 'Comparecimento (ganho)') }

    it 'points the change at the appointment recorded with the move' do
      result = move(target_stage_id: attended_stage.id, attendance: { realized_amount: 800 })

      expect(result.change.appointment).to eq(conversation.appointments.sole)
      expect(result.change.appointment).to have_attributes(status: 'attended', realized_amount_cents: 80_000)
    end

    it 'points the change at the card appointment when the move carries no block' do
      appointment = create(:appointment, account: account, conversation: conversation, expected_amount_cents: 40_000)

      expect(move(target_stage_id: attended_stage.id).change.appointment).to eq(appointment)
    end
  end

  # A wait on silence must not read its own move as the conversation coming alive, so the event
  # names the rule that made the move.
  it 'tells the listeners which automation made the move' do
    rule = create(:automation_rule, account: account)
    allow(Rails.configuration.dispatcher).to receive(:dispatch)
    Current.executed_by = rule

    move(target_stage_id: stage.id)

    expect(Rails.configuration.dispatcher).to have_received(:dispatch)
      .with(Events::Types::FUNNEL_UPDATED, anything, hash_including(performed_by: rule))
  ensure
    Current.reset
  end
end
