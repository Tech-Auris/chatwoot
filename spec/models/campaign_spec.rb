# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Campaign do
  describe 'associations' do
    it { is_expected.to belong_to(:account) }
    it { is_expected.to belong_to(:inbox) }
  end

  describe 'cadence_seconds' do
    # The floor exists so no path — form, API or console — can queue a campaign
    # that bursts faster than the number's reputation tolerates.
    it 'refuses anything below the ten second floor' do
      campaign = build(:campaign, cadence_seconds: 5)

      expect(campaign).not_to be_valid
      expect(campaign.errors[:cadence_seconds]).to be_present
    end

    it 'accepts the floor and above' do
      expect(build(:campaign, cadence_seconds: Campaign::MIN_CADENCE_SECONDS)).to be_valid
      expect(build(:campaign, cadence_seconds: 600)).to be_valid
    end

    it 'defaults to the floor so existing flows keep a safe spacing' do
      expect(create(:campaign).cadence_seconds).to eq(Campaign::MIN_CADENCE_SECONDS)
    end
  end

  # The window on created_at is what keeps this off a full scan of a large
  # account's messages, which hit the statement timeout without it.
  describe '#sent_messages' do
    let(:campaign) { create(:campaign, scheduled_at: 1.day.ago) }
    let(:conversation) { create(:conversation, account: campaign.account, inbox: campaign.inbox) }

    it 'returns the account messages tagged with the campaign, from an hour before its schedule' do
      sent = create(:message, account: campaign.account, conversation: conversation, additional_attributes: { campaign_id: campaign.id })
      create(:message, account: campaign.account, conversation: conversation, additional_attributes: { campaign_id: campaign.id + 1 })
      create(:message, account: campaign.account, conversation: conversation, additional_attributes: { campaign_id: campaign.id },
                       created_at: 2.days.ago)

      expect(campaign.sent_messages).to contain_exactly(sent)
    end
  end

  describe '.before_create' do
    let(:account) { create(:account) }
    let(:website_channel) { create(:channel_widget, account: account) }
    let(:website_inbox) { create(:inbox, channel: website_channel, account: account) }
    let(:campaign) { build(:campaign, account: account, inbox: website_inbox, display_id: nil, trigger_rules: { url: 'https://test.com' }) }

    before do
      campaign.save!
      campaign.reload
    end

    it 'runs before_create callbacks' do
      expect(campaign.display_id).to eq(1)
    end
  end

  context 'when Inbox other then Website or Twilio SMS' do
    before do
      stub_request(:post, /graph.facebook.com/)
    end

    let(:account) { create(:account) }
    let!(:facebook_channel) { create(:channel_facebook_page, account: account) }
    let!(:facebook_inbox) { create(:inbox, channel: facebook_channel, account: account) }
    let(:campaign) { build(:campaign, inbox: facebook_inbox, account: account) }

    it 'would not save the campaigns' do
      expect(campaign.save).to be false
      expect(campaign.errors.full_messages.first).to eq 'Inbox Unsupported Inbox type'
    end
  end

  context 'when a campaign is completed' do
    let(:account) { create(:account) }
    let(:web_widget) { create(:channel_widget, account: account) }
    let!(:campaign) { create(:campaign, account: account, inbox: web_widget.inbox, campaign_status: :completed, trigger_rules: { url: 'https://test.com' }) }

    it 'would prevent further updates' do
      campaign.title = 'new name'
      expect(campaign.save).to be false
      expect(campaign.errors.full_messages.first).to eq 'Status The campaign is already completed'
    end

    it 'can be deleted' do
      campaign.destroy!
      expect(described_class.exists?(campaign.id)).to be false
    end

    it 'cant be triggered' do
      expect(Twilio::OneoffSmsCampaignService).not_to receive(:new).with(campaign: campaign)
      expect(campaign.trigger!).to be_nil
    end
  end

  describe 'ensure_correct_campaign_attributes' do
    context 'when Twilio SMS campaign' do
      let(:account) { create(:account) }
      let!(:twilio_sms) { create(:channel_twilio_sms, account: account) }
      let!(:twilio_inbox) { create(:inbox, channel: twilio_sms, account: account) }
      let(:campaign) { build(:campaign, account: account, inbox: twilio_inbox) }

      it 'only saves campaign type as oneoff and wont leave scheduled_at empty' do
        campaign.campaign_type = 'ongoing'
        campaign.save!
        expect(campaign.reload.campaign_type).to eq 'one_off'
        expect(campaign.scheduled_at.present?).to be true
      end

      it 'calls twilio service on trigger!' do
        sms_service = double
        expect(Twilio::OneoffSmsCampaignService).to receive(:new).with(campaign: campaign).and_return(sms_service)
        expect(sms_service).to receive(:perform)
        campaign.save!
        campaign.trigger!
      end
    end

    context 'when SMS campaign' do
      let(:account) { create(:account) }
      let!(:sms_channel) { create(:channel_sms, account: account) }
      let!(:sms_inbox) { create(:inbox, channel: sms_channel, account: account) }
      let(:campaign) { build(:campaign, account: account, inbox: sms_inbox) }

      it 'only saves campaign type as oneoff and wont leave scheduled_at empty' do
        campaign.campaign_type = 'ongoing'
        campaign.save!
        expect(campaign.reload.campaign_type).to eq 'one_off'
        expect(campaign.scheduled_at.present?).to be true
      end

      it 'calls sms service on trigger!' do
        sms_service = double
        expect(Sms::OneoffSmsCampaignService).to receive(:new).with(campaign: campaign).and_return(sms_service)
        expect(sms_service).to receive(:perform)
        campaign.save!
        campaign.trigger!
      end
    end

    context 'when Website campaign' do
      let(:campaign) { build(:campaign) }

      it 'only saves campaign type as ongoing' do
        campaign.campaign_type = 'one_off'
        campaign.save!
        expect(campaign.reload.campaign_type).to eq 'ongoing'
      end
    end
  end

  context 'when validating sender' do
    let(:account) { create(:account) }
    let(:user) { create(:user, account: account) }
    let(:web_widget) { create(:channel_widget, account: account) }
    let(:inbox) { create(:inbox, channel: web_widget, account: account) }

    it 'allows sender from the same account' do
      campaign = build(:campaign, inbox: inbox, account: account, sender: user)
      expect(campaign).to be_valid
    end

    it 'does not allow sender from different account' do
      other_account = create(:account)
      other_user = create(:user, account: other_account)
      campaign = build(:campaign, inbox: inbox, account: account, sender: other_user)
      expect(campaign).not_to be_valid
      expect(campaign.errors[:sender_id]).to include(
        'must belong to the same account as the campaign'
      )
    end
  end

  context 'when validating inbox' do
    let(:account) { create(:account) }
    let(:other_account) { create(:account) }
    let(:web_widget) { create(:channel_widget, account: account) }
    let(:inbox) { create(:inbox, channel: web_widget, account: account) }
    let(:other_account_inbox) { create(:inbox, account: other_account) }

    it 'allows inbox from the same account' do
      campaign = build(:campaign, inbox: inbox, account: account)
      expect(campaign).to be_valid
    end

    it 'does not allow inbox from different account' do
      campaign = build(:campaign, inbox: other_account_inbox, account: account)
      expect(campaign).not_to be_valid
      expect(campaign.errors[:inbox_id]).to include(
        'must belong to the same account as the campaign'
      )
    end
  end

  context 'when the WhatsApp template has poor quality' do
    let(:account) { create(:account) }
    let(:channel) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
    end
    let(:template_params) { { 'name' => 'promo', 'language' => 'pt_BR' } }

    def campaign_with_template(quality: nil, status: 'APPROVED')
      channel.message_templates = [{ 'name' => 'promo', 'language' => 'pt_BR', 'status' => status,
                                     'quality_score' => quality && { 'score' => quality } }]
      channel.save!(validate: false)
      build(:campaign, inbox: channel.inbox, account: account, template_params: template_params)
    end

    it 'refuses a Low, paused or disabled template' do
      expect(campaign_with_template(quality: 'RED')).not_to be_valid
      expect(campaign_with_template(status: 'PAUSED')).not_to be_valid
      expect(campaign_with_template(status: 'DISABLED')).not_to be_valid
    end

    it 'accepts a Medium or not yet rated template' do
      expect(campaign_with_template(quality: 'YELLOW')).to be_valid
      expect(campaign_with_template).to be_valid
    end
  end

  context 'when validating the WhatsApp template variables' do
    let(:account) { create(:account) }
    let(:channel) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
    end

    before do
      channel.message_templates = [{ 'name' => 'consulta_liberada', 'language' => 'pt_BR', 'status' => 'APPROVED',
                                     'parameter_format' => 'NAMED',
                                     'components' => [{ 'type' => 'BODY', 'text' => 'Olá {{nome}}, tudo bem?' }] }]
      channel.save!(validate: false)
    end

    def campaign_with(value)
      build(:campaign, inbox: channel.inbox, account: account,
                       template_params: { 'name' => 'consulta_liberada', 'language' => 'pt_BR',
                                          'processed_params' => { 'body' => { 'nome' => value } } })
    end

    it 'accepts tokens that exist and plain text' do
      expect(campaign_with('{{contact.name}}')).to be_valid
      expect(campaign_with(' {{ contact.first_name }} ')).to be_valid
      expect(campaign_with('{{contact.custom_attribute.cidade}}')).to be_valid
      expect(campaign_with('Maria')).to be_valid
    end

    it 'refuses a token that does not exist, naming it' do
      %w[{{contact_nome}} {{contactname}} {{contact.nome}} {{contact}}].each do |value|
        campaign = campaign_with(value)

        expect(campaign).not_to be_valid
        expect(campaign.errors[:base]).to include(
          I18n.t('errors.campaigns.template_variable_unknown', variable: 'nome', token: value.delete(' '))
        )
      end
    end

    it 'refuses an empty variable or one with only spaces' do
      ['', ' ', nil].each do |value|
        campaign = campaign_with(value)

        expect(campaign).not_to be_valid
        expect(campaign.errors[:base]).to include(I18n.t('errors.campaigns.template_variable_blank', variable: 'nome'))
      end
    end

    it 'does not block other changes to a campaign saved before the check' do
      campaign = campaign_with('{{contact_nome}}')
      campaign.save!(validate: false)

      expect(campaign.update(title: 'Novo título')).to be(true)
    end
  end

  describe 'with a saved audience' do
    let(:account) { create(:account) }
    let(:inbox) { create(:inbox, account: account) }

    it 'is not created when the audience is over the limit' do
      stub_const('Audience::MAX_CONTACTS', 0)
      saved = create(:audience, account: account)
      create(:conversation, account: account)

      campaign = build(:campaign, account: account, inbox: inbox, audience: [{ 'type' => 'Audience', 'id' => saved.id }])

      expect(campaign).not_to be_valid
      expect(campaign.errors[:audience].first).to include('more than')
    end

    it 'is not created with an audience of another account' do
      saved = create(:audience)

      campaign = build(:campaign, account: account, inbox: inbox, audience: [{ 'type' => 'Audience', 'id' => saved.id }])

      expect(campaign).not_to be_valid
    end
  end

  describe 'a recurring campaign' do
    let(:account) { create(:account) }
    let(:channel) do
      create(:channel_whatsapp, account: account, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false)
    end
    let(:audience) { create(:audience, account: account) }
    let(:rule) { { 'frequency' => 'weekly', 'interval' => 1, 'week_days' => [1], 'end_type' => 'never' } }

    def recurring(**attributes)
      build(:campaign, account: account, inbox: channel.inbox, audience: [{ 'type' => 'Audience', 'id' => audience.id }],
                       scheduled_at: 1.day.from_now, recurrence_rule: rule, **attributes)
    end

    it 'needs a saved audience and an official API number' do
      expect(recurring).to be_valid

      label = create(:label, account: account)
      expect(recurring(audience: [{ 'type' => 'Label', 'id' => label.id }]).tap(&:validate).errors.attribute_names).to include(:audience)

      baileys = create(:channel_whatsapp, account: account, provider: 'baileys', validate_provider_config: false, sync_templates: false)
      expect(recurring(inbox: baileys.inbox).tap(&:validate).errors.attribute_names).to include(:inbox)
    end

    it 'validates its rule like a recurring scheduled message' do
      expect(recurring(recurrence_rule: rule.merge('frequency' => 'hourly')).tap(&:validate).errors.attribute_names).to include(:recurrence_rule)
    end

    it 'starts active with the first send as its next date, and stays editable' do
      campaign = recurring
      campaign.save!

      expect(campaign).to be_recurrence_active
      expect(campaign.next_run_at).to eq(campaign.scheduled_at)

      expect(campaign.update(title: 'Nova', template_params: { 'name' => 'outro' })).to be(true)
    end
  end
end
