require 'rails_helper'

RSpec.describe Integrations::Clickup::AttachFileJob do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account) }
  let(:ticket) do
    create(:ticket,
           account: account,
           user: agent,
           sync_status: :synced,
           clickup_task_id: 'CU_TASK_1')
  end
  let(:client) { instance_double(Integrations::Clickup::Client, configured?: true) }
  let(:attachment) do
    ticket.attachments.attach(io: StringIO.new('screenshot bytes'), filename: 'evidencia.png', content_type: 'image/png')
    ticket.attachments.last
  end

  before do
    allow(Integrations::Clickup::Client).to receive(:new).and_return(client)
  end

  context 'when the ticket has synced' do
    it 'uploads the file to ClickUp with the correct task id and filename' do
      captured = {}
      allow(client).to receive(:upload_attachment) do |task_id, **kwargs|
        captured[:task_id] = task_id
        captured.merge!(kwargs)
        { 'id' => 'a1' }
      end

      described_class.new.perform(ticket.id, attachment.id)

      expect(captured[:task_id]).to eq(ticket.clickup_task_id)
      expect(captured[:filename]).to eq('evidencia.png')
      expect(captured[:io]).to respond_to(:read)
    end

    it 'purges the local file after uploading — ClickUp is the canonical store' do
      allow(client).to receive(:upload_attachment).and_return({ 'id' => 'a1' })

      expect do
        described_class.new.perform(ticket.id, attachment.id)
      end.to have_enqueued_job(ActiveStorage::PurgeJob)
    end
  end

  context 'when the ticket was not sent to ClickUp' do
    it 'does nothing — CreateTaskJob enqueues the uploads once the task exists' do
      ticket.update!(sync_status: :pending_sync, clickup_task_id: nil)
      allow(client).to receive(:upload_attachment)

      expect do
        described_class.new.perform(ticket.id, attachment.id)
      end.not_to have_enqueued_job(described_class)
      expect(client).not_to have_received(:upload_attachment)
    end
  end

  context 'when the ticket has been deleted before the job runs' do
    it 'is a no-op' do
      ticket_id = ticket.id
      attachment_id = attachment.id
      ticket.destroy!
      expect { described_class.new.perform(ticket_id, attachment_id) }.not_to raise_error
    end
  end

  context 'when ClickUp rejects credentials' do
    it 'drops the file without retrying (auth errors are terminal)' do
      allow(client).to receive(:upload_attachment).and_raise(Integrations::Clickup::Client::Unauthorized, '401')

      expect do
        described_class.new.perform(ticket.id, attachment.id)
      end.not_to have_enqueued_job(described_class)
    end
  end

  context 'when ClickUp is transiently unavailable' do
    before do
      allow(client).to receive(:upload_attachment).and_raise(Integrations::Clickup::Client::ProviderUnavailable, 'timeout')
    end

    it 'reschedules with the next backoff bucket' do
      expect do
        described_class.new.perform(ticket.id, attachment.id, 0)
      end.to have_enqueued_job(described_class).with(ticket.id, attachment.id, 1)
    end

    it 'gives up after MAX_ATTEMPTS' do
      expect do
        described_class.new.perform(ticket.id, attachment.id, described_class::MAX_ATTEMPTS - 1)
      end.not_to have_enqueued_job(described_class)
    end
  end
end
