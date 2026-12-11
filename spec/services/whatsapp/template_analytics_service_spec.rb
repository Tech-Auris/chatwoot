require 'rails_helper'

RSpec.describe Whatsapp::TemplateAnalyticsService do
  let(:account) { create(:account) }
  let(:channel) do
    create(:channel_whatsapp,
           account: account,
           provider: 'whatsapp_cloud',
           validate_provider_config: false,
           sync_templates: false)
  end
  let(:inbox) { channel.inbox }
  let(:conversation) { create(:conversation, inbox: inbox, account: account) }
  let(:template_name) { 'confirmacao_agenda' }
  let(:template_language) { 'pt_BR' }

  # Helper: create outgoing messages, some with template_params, in an
  # arbitrary status. Everything the service reads (source_id, status,
  # additional_attributes, message_type, inbox_id) is set here so each
  # example expresses one situation cleanly.
  def create_template_message(status:, source_id: nil, template_name_override: nil, language_override: nil, created_at: 1.day.ago)
    create(:message,
           inbox: inbox,
           account: account,
           conversation: conversation,
           message_type: :outgoing,
           status: status,
           source_id: source_id,
           created_at: created_at,
           additional_attributes: {
             'template_params' => {
               'name' => template_name_override || template_name,
               'language' => language_override || template_language
             }
           })
  end

  # The analytics of the template under test, cut from the inbox-wide result
  # the same way the controller does.
  def analytics_for(period: '30d', name: template_name, language: template_language)
    result = described_class.new(inbox: inbox, period: period).call.as_json
    described_class.entry_for(result, name, language)
  end

  describe '#call' do
    it 'returns every template the inbox sent, in one query' do
      create_template_message(status: :read, source_id: 'wamid.1')
      create_template_message(status: :delivered, source_id: 'wamid.2', template_name_override: 'lembrete')
      create_template_message(status: :failed, template_name_override: 'lembrete')

      queries = []
      callback = ->(*, payload) { queries << payload[:sql] if payload[:sql].include?('FROM "messages"') }
      result = ActiveSupport::Notifications.subscribed(callback, 'sql.active_record') { described_class.new(inbox: inbox).call }

      expect(queries.size).to eq(1)
      expect(result[:templates].map { |t| [t[:name], t[:language], t[:funnel][:sent]] })
        .to contain_exactly(['confirmacao_agenda', 'pt_br', 1], ['lembrete', 'pt_br', 2])
    end

    it 'lists the most frequent errors among the failed sends' do
      create_template_message(status: :failed).update!(external_error: '131042: Business eligibility payment issue')
      create_template_message(status: :failed, source_id: 'wamid.1').update!(external_error: '131042: Business eligibility payment issue')
      create_template_message(status: :failed).update!(external_error: '(#132001) Template name does not exist in the translation')
      create_template_message(status: :read, source_id: 'wamid.2')

      expect(analytics_for['failure_reasons']).to eq([{ 'error' => '131042: Business eligibility payment issue', 'count' => 2 },
                                                      { 'error' => '(#132001) Template name does not exist in the translation',
                                                        'count' => 1 }])
    end

    it 'returns a full funnel breakdown over the requested window' do
      # 5 attempts total in the 30d window:
      # 3 accepted (source_id set) → 1 read, 1 delivered, 1 failed after accept
      # 2 rejected by Meta at request time (source_id nil, status failed)
      create_template_message(status: :read, source_id: 'wamid.1')
      create_template_message(status: :delivered, source_id: 'wamid.2')
      create_template_message(status: :failed, source_id: 'wamid.3')
      create_template_message(status: :failed, source_id: nil)
      create_template_message(status: :failed, source_id: nil)

      result = described_class.new(inbox: inbox, period: '30d').call

      expect(result[:period]).to eq('30d')
      expect(result[:period_days]).to eq(30)
      expect(analytics_for['funnel']).to include(
        'sent' => 5,
        'accepted_by_meta' => 3,
        'failed_sync' => 2,
        'delivered' => 2,
        'read' => 1,
        'failed_after_accept' => 1
      )
    end

    it 'is case-insensitive on the template language' do
      # Users can save the template as pt_BR in Meta but the send-time
      # payload sometimes lowercases it depending on the caller. The
      # analytics query normalises both sides so counts stay consistent.
      create_template_message(status: :delivered, source_id: 'wamid.a', language_override: 'PT_BR')
      create_template_message(status: :read, source_id: 'wamid.b', language_override: 'pt_br')

      expect(analytics_for(language: 'pt_BR')['funnel']['sent']).to eq(2)
    end

    it 'ignores messages outside the requested window' do
      # 45 days ago is inside 90d but outside 30d — the 30d call must
      # skip it, the 90d call must include it.
      create_template_message(status: :delivered, source_id: 'wamid.old', created_at: 45.days.ago)
      create_template_message(status: :delivered, source_id: 'wamid.recent', created_at: 3.days.ago)

      expect(analytics_for(period: '30d')['funnel']['sent']).to eq(1)
      expect(analytics_for(period: '90d')['funnel']['sent']).to eq(2)
    end

    it 'does not leak messages of other templates, other inboxes or non-template sends' do
      other_inbox = create(:inbox, account: account)
      # Same account, other inbox — must not count
      create(:message,
             inbox: other_inbox, account: account,
             conversation: create(:conversation, inbox: other_inbox, account: account),
             message_type: :outgoing, status: :read, source_id: 'wamid.other',
             additional_attributes: { 'template_params' => { 'name' => template_name, 'language' => template_language } })
      # Same inbox, other template
      create_template_message(status: :read, source_id: 'wamid.a', template_name_override: 'lembrete')
      # Same inbox, plain outgoing message
      create(:message, inbox: inbox, account: account, conversation: conversation, message_type: :outgoing, status: :read)
      # Match
      create_template_message(status: :read, source_id: 'wamid.match')

      expect(analytics_for['funnel']['sent']).to eq(1)
    end

    it 'falls back to 30d when the period value is not one of the allowed keys' do
      expect(described_class.new(inbox: inbox, period: 'lifetime').call[:period]).to eq('30d')
    end

    it 'returns a zeroed funnel when no messages match' do
      expect(analytics_for(period: '7d')).to include(
        'funnel' => { 'sent' => 0, 'accepted_by_meta' => 0, 'failed_sync' => 0, 'delivered' => 0, 'read' => 0, 'failed_after_accept' => 0 },
        'failure_reasons' => []
      )
    end
  end
end
