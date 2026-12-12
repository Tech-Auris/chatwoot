require 'rails_helper'

RSpec.describe Tickets::CreateService do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:message) { create(:message, account: account, conversation: conversation) }
  let(:user) { create(:user, account: account) }

  let(:service) do
    described_class.new(
      user: user,
      message: message,
      params: { relatar_problema: 'IA respondeu errado', comportamento_esperado: 'Deveria ser em português' }
    )
  end

  it 'creates a Ticket scoped to the message and its conversation' do
    ticket = service.perform

    expect(ticket).to be_persisted
    expect(ticket.account_id).to eq(account.id)
    expect(ticket.user_id).to eq(user.id)
    expect(ticket.conversation_id).to eq(conversation.id)
    expect(ticket.context).to eq(message)
    expect(ticket.relatar_problema).to eq('IA respondeu errado')
    expect(ticket.comportamento_esperado).to eq('Deveria ser em português')
  end

  it 'starts as pending_sync so the CreateTaskJob owns the transition' do
    ticket = service.perform
    expect(ticket).to be_sync_pending_sync
  end

  it 'stores nil for blank comportamento_esperado instead of an empty string' do
    svc = described_class.new(
      user: user,
      message: message,
      params: { relatar_problema: 'algo', comportamento_esperado: '   ' }
    )
    expect(svc.perform.comportamento_esperado).to be_nil
  end

  it 'enqueues the ClickUp sync job with the fresh ticket id' do
    expect { service.perform }.to have_enqueued_job(Integrations::Clickup::CreateTaskJob)
  end

  it 'keeps the attachments on the ticket until the task exists' do
    svc = described_class.new(
      user: user, message: message,
      params: { relatar_problema: 'algo', comportamento_esperado: 'outro' },
      attachments: [Rack::Test::UploadedFile.new(StringIO.new('bytes'), 'image/png', original_filename: 'print.png')]
    )

    expect(svc.perform.attachments.map { |file| file.filename.to_s }).to eq(['print.png'])
  end

  context 'when the account does not require approval' do
    it 'sends the ticket straight away, as before' do
      expect { expect(service.perform).to be_approval_not_required }.to have_enqueued_job(Integrations::Clickup::CreateTaskJob)
    end
  end

  context 'when the account requires approval' do
    let!(:manager) { create(:user, account: account, role: :manager) }

    before { account.update!(ticket_approval_required: true) }

    it 'holds the ticket of an agent for approval, mails the approvers and does not send it' do
      expect do
        ticket = service.perform
        expect(ticket).to be_approval_pending
      end.not_to have_enqueued_job(Integrations::Clickup::CreateTaskJob)

      expect(ActionMailer::MailDeliveryJob).to have_been_enqueued.with('AdministratorNotifications::TicketApprovalMailer', 'pending_approval',
                                                                       'deliver_now', anything)
    end

    it 'sends the ticket of an approver straight away, approved by them' do
      svc = described_class.new(user: manager, message: message,
                                params: { relatar_problema: 'IA errou', comportamento_esperado: 'Corrigir' })

      ticket = nil
      expect { ticket = svc.perform }.to have_enqueued_job(Integrations::Clickup::CreateTaskJob)
      expect(ticket).to be_approval_approved
      expect(ticket.approved_by).to eq(manager)
      expect(ticket.approval_decided_at).to be_present
    end
  end
end
