require 'rails_helper'

RSpec.describe Conversations::TrackedLinkAttributionService do
  let(:link) { create(:tracked_link) }
  let(:inbox) { link.inbox }
  let(:conversation) { create(:conversation, inbox: inbox, account: inbox.account) }

  def receive(body, target = conversation)
    create(:message, conversation: target, inbox: target.inbox, account: target.account, message_type: :incoming, content: body)
    described_class.new(inbox: target.inbox, conversation: target, message_body: body).perform
  end

  it 'gives the conversation the origem and campaign of the link whose code is in the first message' do
    receive("Olá! Quero agendar uma avaliação. (cód. #{link.code})")

    expect(conversation.reload.origem).to eq('Google Meu Negócio')
    expect(conversation.additional_attributes['campaign_referral']).to include(
      'source_type' => 'tracked_link', 'source_id' => "tl_#{link.id}", 'tracked_link_id' => link.id.to_s,
      'title' => link.name, 'campaign_name' => 'Unidade Centro'
    )
  end

  it 'matches the code case-insensitively and without the accent' do
    receive("oi cod #{link.code.downcase}")

    expect(conversation.reload.origem).to eq('Google Meu Negócio')
  end

  it 'copies the click params and links the most recent unmatched click to the conversation' do
    create(:tracked_link_click, tracked_link: link, params: { 'gclid' => 'old' }, created_at: 2.hours.ago)
    click = create(:tracked_link_click, tracked_link: link, params: { 'gclid' => 'abc', 'utm_source' => 'site' })

    receive("Oi (cód. #{link.code})")

    expect(conversation.reload.additional_attributes['campaign_referral']).to include('gclid' => 'abc', 'utm_source' => 'site')
    expect(click.reload.conversation_id).to eq(conversation.id)
  end

  it 'does nothing without a code' do
    receive('Olá! Quero agendar uma avaliação.')

    expect(conversation.reload.origem).to be_nil
    expect(conversation.additional_attributes['campaign_referral']).to be_nil
  end

  it 'ignores a deactivated link' do
    link.update!(active: false)
    receive("Oi (cód. #{link.code})")

    expect(conversation.reload.origem).to be_nil
  end

  it 'ignores the code of a link from another inbox of the same account' do
    other_inbox = create(:channel_whatsapp, account: inbox.account, sync_templates: false, validate_provider_config: false).inbox
    other_conversation = create(:conversation, inbox: other_inbox, account: inbox.account)
    receive("Oi (cód. #{link.code})", other_conversation)

    expect(other_conversation.reload.origem).to be_nil
  end

  it 'ignores the code of a link from another account' do
    other_link = create(:tracked_link)
    receive("Oi (cód. #{other_link.code})")

    expect(conversation.reload.origem).to be_nil
  end

  it 'does not overwrite an origem the conversation already has' do
    conversation.update!(origem: 'Facebook')
    receive("Oi (cód. #{link.code})")

    expect(conversation.reload.origem).to eq('Facebook')
    expect(conversation.additional_attributes['campaign_referral']).to be_nil
  end

  it 'only looks at the first incoming message of the conversation' do
    create(:message, conversation: conversation, inbox: inbox, account: inbox.account, message_type: :incoming, content: 'Oi')
    receive("(cód. #{link.code})")

    expect(conversation.reload.origem).to be_nil
  end
end
