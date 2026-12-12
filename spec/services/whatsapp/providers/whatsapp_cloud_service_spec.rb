require 'rails_helper'

describe Whatsapp::Providers::WhatsappCloudService do
  subject(:service) { described_class.new(whatsapp_channel: whatsapp_channel) }

  let(:conversation) { create(:conversation, inbox: whatsapp_channel.inbox) }
  let(:whatsapp_channel) { create(:channel_whatsapp, provider: 'whatsapp_cloud', validate_provider_config: false, sync_templates: false) }

  let(:message) do
    create(:message, conversation: conversation, message_type: :outgoing, content: 'test', inbox: whatsapp_channel.inbox, source_id: 'external_id')
  end

  let(:message_with_reply) do
    create(:message, conversation: conversation, message_type: :outgoing, content: 'reply', inbox: whatsapp_channel.inbox,
                     content_attributes: { in_reply_to: message.id })
  end

  let(:response_headers) { { 'Content-Type' => 'application/json' } }
  let(:whatsapp_response) { { messages: [{ id: 'message_id' }] } }

  before do
    stub_request(:get, 'https://graph.facebook.com/v22.0/123456789/message_templates?access_token=test_key')
  end

  describe '#send_message' do
    context 'when called' do
      it 'calls message endpoints for normal messages' do
        stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
          .with(
            body: {
              messaging_product: 'whatsapp',
              context: nil,
              to: '+123456789',
              text: { body: message.content },
              type: 'text'
            }.to_json
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message)).to eq 'message_id'
      end

      it 'calls message endpoints for a reply to messages' do
        stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
          .with(
            body: {
              messaging_product: 'whatsapp',
              context: {
                message_id: message.source_id
              },
              to: '+123456789',
              text: { body: message_with_reply.content },
              type: 'text'
            }.to_json
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message_with_reply)).to eq 'message_id'
      end

      it 'calls message endpoints for image attachment message messages' do
        attachment = message.attachments.new(account_id: message.account_id, file_type: :image)
        attachment.file.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')

        stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with(
            body: hash_including({
                                   messaging_product: 'whatsapp',
                                   to: '+123456789',
                                   type: 'image',
                                   image: WebMock::API.hash_including({ caption: message.content, link: anything })
                                 })
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message)).to eq 'message_id'
      end

      it 'calls message endpoints for document attachment message messages' do
        attachment = message.attachments.new(account_id: message.account_id, file_type: :file)
        attachment.file.attach(io: Rails.root.join('spec/assets/sample.pdf').open, filename: 'sample.pdf', content_type: 'application/pdf')

        # ref: https://github.com/bblimke/webmock/issues/900
        # reason for Webmock::API.hash_including
        stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with(
            body: hash_including({
                                   messaging_product: 'whatsapp',
                                   to: '+123456789',
                                   type: 'document',
                                   document: WebMock::API.hash_including({ filename: 'sample.pdf', caption: message.content, link: anything })
                                 })
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message)).to eq 'message_id'
      end

      it 'calls message endpoints for audio attachment message' do
        attachment = message.attachments.new(account_id: message.account_id, file_type: :audio)
        attachment.file.attach(io: Rails.root.join('spec/assets/sample.mp3').open, filename: 'sample.mp3', content_type: 'audio/mpeg')

        stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with(
            body: hash_including({
                                   messaging_product: 'whatsapp',
                                   to: '+123456789',
                                   type: 'audio',
                                   audio: WebMock::API.hash_including({ link: anything })
                                 })
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message)).to eq 'message_id'
      end

      %w[sample.mp3 sample.m4a sample.aac].each do |fixture|
        it "sends the voice flag for a recorded #{fixture.split('.').last} too" do
          attachment = message.attachments.new(account_id: message.account_id, file_type: :audio, meta: { 'is_recorded_audio' => true })
          attachment.file.attach(io: Rails.root.join("spec/assets/#{fixture}").open, filename: fixture)

          stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
            .with(
              body: hash_including({
                                     messaging_product: 'whatsapp',
                                     to: '+123456789',
                                     type: 'audio',
                                     audio: WebMock::API.hash_including({ link: anything, voice: true })
                                   })
            )
            .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
          expect(service.send_message('+123456789', message)).to eq 'message_id'
        end
      end

      ['audio/ogg; codecs=opus', 'AUDIO/OGG', ' audio/ogg ; codecs=opus'].each do |stored|
        it "reads the media type out of #{stored.inspect}" do
          attachment = message.attachments.new(account_id: message.account_id, file_type: :audio, meta: { 'is_recorded_audio' => true })
          attachment.file.attach(io: Rails.root.join('spec/assets/sample.ogg').open, filename: 'voice.ogg')
          attachment.save!
          attachment.file.blob.update_column(:content_type, stored) # rubocop:disable Rails/SkipsModelValidations
          message.attachments.reload

          stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
            .with(
              body: hash_including({
                                     messaging_product: 'whatsapp',
                                     to: '+123456789',
                                     type: 'audio',
                                     audio: WebMock::API.hash_including({ link: anything, voice: true })
                                   })
            )
            .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
          expect(service.send_message('+123456789', message)).to eq 'message_id'
        end
      end

      it 'leaves the voice flag off when the recorded audio goes out as a document' do
        attachment = message.attachments.new(account_id: message.account_id, file_type: :file, meta: { 'is_recorded_audio' => true })
        attachment.file.attach(io: Rails.root.join('spec/assets/sample.mp3').open, filename: 'sample.mp3')

        stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with(body: hash_including({ messaging_product: 'whatsapp', to: '+123456789', type: 'document' }))
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)

        expect(service.send_message('+123456789', message)).to eq 'message_id'
        expect(WebMock).not_to(have_requested(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with { |req| JSON.parse(req.body).dig('document', 'voice') })
      end

      it 'leaves the voice flag off when the audio is not flagged as recorded' do
        attachment = message.attachments.new(account_id: message.account_id, file_type: :audio, meta: { 'is_recorded_audio' => false })
        attachment.file.attach(io: Rails.root.join('spec/assets/sample.ogg').open, filename: 'voice.ogg')

        stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with(
            body: hash_including({
                                   messaging_product: 'whatsapp',
                                   to: '+123456789',
                                   type: 'audio',
                                   audio: WebMock::API.hash_including({ link: anything })
                                 })
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)

        expect(service.send_message('+123456789', message)).to eq 'message_id'
        expect(WebMock).not_to(have_requested(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with { |req| JSON.parse(req.body).dig('audio', 'voice') })
      end

      it 'leaves the voice flag off for an audio type WhatsApp does not accept for voice' do
        attachment = message.attachments.new(account_id: message.account_id, file_type: :audio, meta: { 'is_recorded_audio' => true })
        attachment.file.attach(io: Rails.root.join('spec/assets/sample.wav').open, filename: 'sample.wav')

        stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with(
            body: hash_including({
                                   messaging_product: 'whatsapp',
                                   to: '+123456789',
                                   type: 'audio',
                                   audio: WebMock::API.hash_including({ link: anything })
                                 })
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)

        expect(service.send_message('+123456789', message)).to eq 'message_id'
        expect(WebMock).not_to(have_requested(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with { |req| JSON.parse(req.body).dig('audio', 'voice') })
      end

      it 'sends voice flag for recorded audio in ogg format' do
        attachment = message.attachments.new(account_id: message.account_id, file_type: :audio, meta: { 'is_recorded_audio' => true })
        attachment.file.attach(io: Rails.root.join('spec/assets/sample.ogg').open, filename: 'sample.ogg', content_type: 'audio/ogg')

        stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with(
            body: hash_including({
                                   messaging_product: 'whatsapp',
                                   to: '+123456789',
                                   type: 'audio',
                                   audio: WebMock::API.hash_including({ link: anything, voice: true })
                                 })
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message)).to eq 'message_id'
      end

      it 'normalizes audio/opus to audio/ogg and sends voice flag for recorded audio' do
        attachment = message.attachments.new(account_id: message.account_id, file_type: :audio, meta: { 'is_recorded_audio' => true })
        attachment.file.attach(io: Rails.root.join('spec/assets/sample.ogg').open, filename: 'sample.ogg', content_type: 'audio/ogg')
        attachment.save!
        # Simulate Marcel detecting audio/opus (as happens with OGG Opus files in Marcel 1.1.0)
        attachment.file.blob.update_column(:content_type, 'audio/opus') # rubocop:disable Rails/SkipsModelValidations
        attachment.file.blob.reload

        stub_request(:post, 'https://graph.facebook.com/v24.0/123456789/messages')
          .with(
            body: hash_including({
                                   messaging_product: 'whatsapp',
                                   to: '+123456789',
                                   type: 'audio',
                                   audio: WebMock::API.hash_including({ link: anything, voice: true })
                                 })
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message)).to eq 'message_id'
        expect(attachment.file.blob.reload.content_type).to eq('audio/ogg')
      end
    end
  end

  describe '#send_interactive message' do
    context 'when called' do
      it 'calls message endpoints with button payload when number of items is less than or equal to 3' do
        message = create(:message, message_type: :outgoing, content: 'test',
                                   inbox: whatsapp_channel.inbox, content_type: 'input_select',
                                   content_attributes: {
                                     items: [
                                       { title: 'Burito', value: 'Burito' },
                                       { title: 'Pasta', value: 'Pasta' },
                                       { title: 'Sushi', value: 'Sushi' }
                                     ]
                                   })
        stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
          .with(
            body: {
              messaging_product: 'whatsapp', to: '+123456789',
              interactive: {
                type: 'button',
                body: {
                  text: 'test'
                },
                action: '{"buttons":[{"type":"reply","reply":{"id":"Burito","title":"Burito"}},{"type":"reply",' \
                        '"reply":{"id":"Pasta","title":"Pasta"}},{"type":"reply","reply":{"id":"Sushi","title":"Sushi"}}]}'
              }, type: 'interactive'
            }.to_json
          ).to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message)).to eq 'message_id'
      end

      it 'calls message endpoints with list payload when number of items is greater than 3' do
        items = %w[Burito Pasta Sushi Salad].map { |i| { title: i, value: i } }
        message = create(:message, message_type: :outgoing, content: 'test', inbox: whatsapp_channel.inbox,
                                   content_type: 'input_select', content_attributes: { items: items })

        expected_action = {
          button: I18n.t('conversations.messages.whatsapp.list_button_label'),
          sections: [{ rows: %w[Burito Pasta Sushi Salad].map { |i| { id: i, title: i } } }]
        }.to_json

        stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
          .with(
            body: {
              messaging_product: 'whatsapp', to: '+123456789',
              interactive: {
                type: 'list',
                body: {
                  text: 'test'
                },
                action: expected_action
              },
              type: 'interactive'
            }.to_json
          ).to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)
        expect(service.send_message('+123456789', message)).to eq 'message_id'
      end
    end
  end

  describe '#send_template' do
    let(:template_info) do
      {
        name: 'test_template',
        namespace: 'test_namespace',
        lang_code: 'en_US',
        parameters: [{ type: 'text', text: 'test' }]
      }
    end

    let(:template_body) do
      {
        messaging_product: 'whatsapp',
        recipient_type: 'individual', # Added recipient_type field
        to: '+123456789',
        type: 'template',
        template: {
          name: template_info[:name],
          language: {
            policy: 'deterministic',
            code: template_info[:lang_code]
          },
          components: template_info[:parameters] # Changed to use parameters directly (enhanced format)
        }
      }
    end

    context 'when called' do
      it 'calls message endpoints with template params for template messages' do
        stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
          .with(
            body: template_body.to_json
          )
          .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)

        expect(service.send_template('+123456789', template_info, message)).to eq('message_id')
      end
    end
  end

  describe '#sync_templates' do
    context 'when called' do
      let(:templates_url) do
        "https://graph.facebook.com/v22.0/123456789/message_templates?fields=#{described_class::TEMPLATE_FIELDS}&access_token=test_key"
      end

      it 'updated the message templates' do
        stub_request(:get, templates_url)
          .to_return(
            { status: 200, headers: response_headers,
              body: { data: [
                { id: '123456789', name: 'test_template' }
              ], paging: { next: templates_url } }.to_json },
            { status: 200, headers: response_headers,
              body: { data: [
                { id: '123456789', name: 'next_template' }
              ], paging: { next: templates_url } }.to_json },
            { status: 200, headers: response_headers,
              body: { data: [
                { id: '123456789', name: 'last_template' }
              ], paging: { prev: templates_url } }.to_json }
          )

        timstamp = whatsapp_channel.reload.message_templates_last_updated
        expect(subject.sync_templates).to be(true)
        expect(whatsapp_channel.reload.message_templates.first).to eq({ id: '123456789', name: 'test_template' }.stringify_keys)
        expect(whatsapp_channel.reload.message_templates.second).to eq({ id: '123456789', name: 'next_template' }.stringify_keys)
        expect(whatsapp_channel.reload.message_templates.last).to eq({ id: '123456789', name: 'last_template' }.stringify_keys)
        expect(whatsapp_channel.reload.message_templates_last_updated).not_to eq(timstamp)
      end

      it 'keeps the cached list and its sync time when Meta answers with an error' do
        whatsapp_channel.update_columns(message_templates: [{ 'id' => '1' }], message_templates_last_updated: 1.day.ago) # rubocop:disable Rails/SkipsModelValidations
        stub_request(:get, templates_url).to_return(status: 401)

        expect { expect(subject.sync_templates).to be(false) }.not_to(change { whatsapp_channel.reload.attributes })
      end

      it 'keeps the cached list when a later page fails' do
        whatsapp_channel.update_columns(message_templates: [{ 'id' => '1' }]) # rubocop:disable Rails/SkipsModelValidations
        stub_request(:get, templates_url).to_return(
          { status: 200, headers: response_headers, body: { data: [{ id: '2' }], paging: { next: templates_url } }.to_json },
          { status: 500 }
        )

        expect(subject.sync_templates).to be(false)
        expect(whatsapp_channel.reload.message_templates).to eq([{ 'id' => '1' }])
      end

      it 'clears the list when the WABA has no templates left' do
        whatsapp_channel.update_columns(message_templates: [{ 'id' => '1' }]) # rubocop:disable Rails/SkipsModelValidations
        stub_request(:get, templates_url).to_return(status: 200, headers: response_headers, body: { data: [] }.to_json)

        expect(subject.sync_templates).to be(true)
        expect(whatsapp_channel.reload.message_templates).to eq([])
      end

      # Meta's `example.header_handle` on IMAGE-header templates is a
      # `scontent.whatsapp.net` preview URL, not a reusable media
      # reference. The sync uploads it to `/PHONE_NUMBER_ID/media` and
      # stores the returned id on the template, so the send flow can
      # send `{image: {id: ...}}` instead of a URL Meta cannot fetch.
      it 'resolves a header_media_id for templates with an IMAGE header' do
        stub_request(:get, templates_url)
          .to_return(status: 200, headers: response_headers, body: {
            data: [
              { id: '1', name: 'confirmacao',
                components: [
                  { type: 'HEADER', format: 'IMAGE',
                    example: { header_handle: ['https://scontent.whatsapp.net/preview.png'] } },
                  { type: 'BODY', text: 'Olá' }
                ] }
            ]
          }.to_json)

        # rubocop:disable RSpec/SubjectStub -- Meta media upload is covered by its own spec; here we assert the sync wiring
        allow(subject).to receive(:upload_media_from_url)
          .with('https://scontent.whatsapp.net/preview.png')
          .and_return(success: true, id: 'FRESH_MEDIA_ID')
        # rubocop:enable RSpec/SubjectStub

        subject.sync_templates

        template = whatsapp_channel.reload.message_templates.first
        expect(template['header_media_id']).to eq('FRESH_MEDIA_ID')
        expect(template['header_media_source_url']).to eq('https://scontent.whatsapp.net/preview.png')
      end

      # Sync runs on a schedule and re-uploading unchanged headers would
      # waste one Meta media POST per template per sync. The cache keys
      # off the preview URL, so a stable one lets us short-circuit.
      it 'reuses the existing header_media_id when the source URL has not changed' do
        whatsapp_channel.update!(message_templates: [
                                   { 'id' => '1', 'name' => 'confirmacao',
                                     'header_media_id' => 'CACHED_ID',
                                     'header_media_source_url' => 'https://scontent.whatsapp.net/preview.png',
                                     'components' => [
                                       { 'type' => 'HEADER', 'format' => 'IMAGE',
                                         'example' => { 'header_handle' => ['https://scontent.whatsapp.net/preview.png'] } }
                                     ] }
                                 ])

        stub_request(:get, templates_url)
          .to_return(status: 200, headers: response_headers, body: {
            data: [
              { id: '1', name: 'confirmacao',
                components: [
                  { type: 'HEADER', format: 'IMAGE',
                    example: { header_handle: ['https://scontent.whatsapp.net/preview.png'] } }
                ] }
            ]
          }.to_json)

        expect(subject).not_to receive(:upload_media_from_url) # rubocop:disable RSpec/SubjectStub -- boundary the test guards is exactly "no upload happens"

        subject.sync_templates

        template = whatsapp_channel.reload.message_templates.first
        expect(template['header_media_id']).to eq('CACHED_ID')
      end

      # Meta signs the preview URL and the `oh`/`oe` params change on every
      # listing. Keying the cache on the full URL re-uploaded every header on
      # every sync and the on-demand sync hit the 15s request timeout.
      it 'reuses the existing header_media_id when only the signed query of the URL changed' do
        whatsapp_channel.update!(message_templates: [
                                   { 'id' => '1', 'name' => 'confirmacao',
                                     'header_media_id' => 'CACHED_ID',
                                     'header_media_source_url' => 'https://scontent.whatsapp.net/v/preview.png?oh=old&oe=111',
                                     'components' => [] }
                                 ])

        stub_request(:get, templates_url)
          .to_return(status: 200, headers: response_headers, body: {
            data: [
              { id: '1', name: 'confirmacao',
                components: [
                  { type: 'HEADER', format: 'IMAGE',
                    example: { header_handle: ['https://scontent.whatsapp.net/v/preview.png?oh=new&oe=222'] } }
                ] }
            ]
          }.to_json)

        expect(subject).not_to receive(:upload_media_from_url) # rubocop:disable RSpec/SubjectStub -- boundary the test guards is exactly "no upload happens"

        subject.sync_templates

        template = whatsapp_channel.reload.message_templates.first
        expect(template['header_media_id']).to eq('CACHED_ID')
        expect(template['header_media_source_url']).to eq('https://scontent.whatsapp.net/v/preview.png?oh=new&oe=222')
      end

      it 'uploads again when the header file itself changed' do
        whatsapp_channel.update!(message_templates: [
                                   { 'id' => '1', 'name' => 'confirmacao',
                                     'header_media_id' => 'CACHED_ID',
                                     'header_media_source_url' => 'https://scontent.whatsapp.net/v/old.png?oh=a',
                                     'components' => [] }
                                 ])

        stub_request(:get, templates_url)
          .to_return(status: 200, headers: response_headers, body: {
            data: [
              { id: '1', name: 'confirmacao',
                components: [
                  { type: 'HEADER', format: 'IMAGE', example: { header_handle: ['https://scontent.whatsapp.net/v/new.png?oh=b'] } }
                ] }
            ]
          }.to_json)

        # rubocop:disable RSpec/SubjectStub -- Meta media upload is covered by its own spec; here we assert the sync wiring
        allow(subject).to receive(:upload_media_from_url).and_return(success: true, id: 'FRESH_MEDIA_ID')
        # rubocop:enable RSpec/SubjectStub

        subject.sync_templates

        expect(whatsapp_channel.reload.message_templates.first['header_media_id']).to eq('FRESH_MEDIA_ID')
      end
    end
  end

  describe '#upload_media_from_url' do
    # HTTParty's streamed multipart dropped the blank line after the text
    # fields and Meta answered "(#100) The parameter file is required".
    it 'sends a well-formed multipart body to Meta' do
      stub_request(:get, 'https://scontent.whatsapp.net/preview.png')
        .to_return(status: 200, body: 'png-bytes', headers: { 'Content-Type' => 'image/png' })
      upload = stub_request(:post, 'https://graph.facebook.com/v22.0/123456789/media')
               .with { |req| req.body.include?("name=\"messaging_product\"\r\n\r\nwhatsapp") && req.body.include?('png-bytes') }
               .to_return(status: 200, body: { id: 'MEDIA_ID' }.to_json, headers: response_headers)

      expect(subject.upload_media_from_url('https://scontent.whatsapp.net/preview.png')).to eq(success: true, id: 'MEDIA_ID')
      expect(upload).to have_been_requested
    end

    # A hung Meta upload must fail this one header, not the whole sync.
    it 'returns a failure when Meta does not answer in time' do
      stub_request(:get, 'https://scontent.whatsapp.net/preview.png')
        .to_return(status: 200, body: 'png-bytes', headers: { 'Content-Type' => 'image/png' })
      stub_request(:post, 'https://graph.facebook.com/v22.0/123456789/media').to_timeout

      expect(subject.upload_media_from_url('https://scontent.whatsapp.net/preview.png')).to include(success: false)
    end
  end

  describe '#send_template regenerating header media on 131053' do
    let(:template_info) do
      {
        name: 'confirmacao',
        namespace: nil,
        lang_code: 'pt_BR',
        language: 'pt_BR',
        parameters: [{ type: 'header', parameters: [{ type: 'image', image: { id: 'OLD_ID' } }] }]
      }
    end

    before do
      whatsapp_channel.update!(message_templates: [
                                 { 'name' => 'confirmacao', 'language' => 'pt_BR',
                                   'header_media_id' => 'OLD_ID',
                                   'header_media_source_url' => 'https://scontent.whatsapp.net/preview.png',
                                   'components' => [
                                     { 'type' => 'HEADER', 'format' => 'IMAGE',
                                       'example' => { 'header_handle' => ['https://scontent.whatsapp.net/preview.png'] } }
                                   ] }
                               ])
    end

    it 'refreshes the cached media_id and retries the send once' do
      failure = { error: { code: 131_053, message: 'Media upload error' } }.to_json
      stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
        .to_return(
          { status: 400, body: failure, headers: response_headers },
          { status: 200, body: whatsapp_response.to_json, headers: response_headers }
        )

      # rubocop:disable RSpec/SubjectStub -- upload is covered separately; here we exercise the retry wiring
      allow(subject).to receive(:upload_media_from_url)
        .with('https://scontent.whatsapp.net/preview.png')
        .and_return(success: true, id: 'FRESH_ID')
      # rubocop:enable RSpec/SubjectStub

      expect(subject.send_template('+123456789', template_info, message)).to eq('message_id')
      expect(whatsapp_channel.reload.message_templates.first['header_media_id']).to eq('FRESH_ID')
      expect(WebMock).to(have_requested(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
        .with { |req| req.body.include?('"image":{"id":"FRESH_ID"}') })
    end

    it 'does not swap a link the operator typed for the template image' do
      failure = { error: { code: 131_053, message: 'Media upload error' } }.to_json
      stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
        .to_return(status: 400, body: failure, headers: response_headers)
      custom = template_info.merge(parameters: [{ type: 'header', parameters: [{ type: 'image', image: { link: 'https://example.com/a.jpg' } }] }])

      expect(subject).not_to receive(:upload_media_from_url) # rubocop:disable RSpec/SubjectStub -- the guard is exactly "no refresh happens"
      expect { subject.send_template('+123456789', custom, message) }.to raise_error(Whatsapp::Providers::TransientError)
    end

    it 'lets the error propagate when the refresh itself fails' do
      failure = { error: { code: 131_053, message: 'Media upload error' } }.to_json
      stub_request(:post, 'https://graph.facebook.com/v13.0/123456789/messages')
        .to_return(status: 400, body: failure, headers: response_headers)

      # rubocop:disable RSpec/SubjectStub -- upload is covered separately; here we assert propagation when it fails
      allow(subject).to receive(:upload_media_from_url).and_return(success: false, error_message: 'oops')
      # rubocop:enable RSpec/SubjectStub

      expect { subject.send_template('+123456789', template_info, message) }
        .to raise_error(Whatsapp::Providers::TransientError)
    end
  end

  describe '#validate_provider_config' do
    context 'when called' do
      it 'returns true if valid' do
        stub_request(:get, 'https://graph.facebook.com/v22.0/123456789/message_templates?access_token=test_key')
        expect(subject.validate_provider_config?).to be(true)
        expect(whatsapp_channel.errors.present?).to be(false)
      end

      it 'returns false if invalid' do
        stub_request(:get, 'https://graph.facebook.com/v22.0/123456789/message_templates?access_token=test_key').to_return(status: 401)
        expect(subject.validate_provider_config?).to be(false)
      end
    end

    context 'when the channel carries a new app secret' do
      let(:me_url) { %r{graph\.facebook\.com/v22\.0/me\?} }

      before do
        stub_request(:get, 'https://graph.facebook.com/v22.0/123456789/message_templates?access_token=test_key')
        whatsapp_channel.provider_config = whatsapp_channel.provider_config.merge('app_secret' => 'new_secret')
      end

      it 'returns true when Meta accepts the appsecret_proof' do
        proof = OpenSSL::HMAC.hexdigest('SHA256', 'new_secret', 'test_key')
        stub_request(:get, me_url).with(query: hash_including('appsecret_proof' => proof)).to_return(status: 200, body: { id: '1' }.to_json)

        expect(subject.validate_provider_config?).to be(true)
      end

      it 'returns false when the secret belongs to another app' do
        stub_request(:get, me_url).to_return(status: 400, body: { error: { message: 'Invalid appsecret_proof provided' } }.to_json)

        expect(subject.validate_provider_config?).to be(false)
      end
    end
  end

  describe 'Ability to configure Base URL' do
    context 'when environment variable WHATSAPP_CLOUD_BASE_URL is not set' do
      it 'uses the default base url' do
        expect(subject.send(:api_base_path)).to eq('https://graph.facebook.com')
      end
    end

    context 'when environment variable WHATSAPP_CLOUD_BASE_URL is set' do
      it 'uses the base url from the environment variable' do
        with_modified_env WHATSAPP_CLOUD_BASE_URL: 'http://test.com' do
          expect(subject.send(:api_base_path)).to eq('http://test.com')
        end
      end
    end
  end

  describe '#handle_error' do
    let(:error_message) { 'Invalid message format' }
    let(:error_response) do
      {
        'error' => {
          'message' => error_message,
          'code' => 100
        }
      }
    end

    let(:error_response_object) do
      instance_double(
        HTTParty::Response,
        body: error_response.to_json,
        parsed_response: error_response
      )
    end

    before do
      allow(Rails.logger).to receive(:error)
    end

    context 'when there is a message' do
      it 'logs error and updates message status' do
        service.instance_variable_set(:@message, message)
        service.send(:handle_error, error_response_object, message)

        expect(message.reload.status).to eq('failed')
        expect(message.reload.external_error).to eq("100: #{error_message}")
      end
    end

    context 'when Meta refuses the send for the payment issue (#131042)' do
      let(:error_message) { 'Business eligibility payment issue' }
      let(:error_response) { { 'error' => { 'message' => error_message, 'code' => 131_042 } } }

      it 'keeps the code on the message and raises the payment alert on the inbox' do
        service.send(:handle_error, error_response_object, message)

        expect(message.reload.external_error).to eq('131042: Business eligibility payment issue')
        expect(whatsapp_channel.reload.payment_issue).to include('source' => 'send_failure')
      end
    end

    context 'when error message is blank' do
      let(:error_response_object) do
        instance_double(
          HTTParty::Response,
          body: '{}',
          parsed_response: {}
        )
      end

      it 'logs error but does not update message' do
        service.instance_variable_set(:@message, message)
        service.send(:handle_error, error_response_object, message)

        expect(message.reload.status).not_to eq('failed')
        expect(message.reload.external_error).to be_nil
      end
    end

    context 'when Meta refuses because the patient stopped marketing messages (#131050)' do
      let(:error_response) do
        { 'error' => { 'message' => 'Unable to deliver the message', 'code' => 131_050 } }
      end

      it 'marks the message failed and turns the contact marketing opt-out on' do
        service.send(:handle_error, error_response_object, message)

        expect(message.reload.status).to eq('failed')
        expect(message.conversation.contact.reload).to have_attributes(marketing_opt_out: true, marketing_opt_out_source: 'meta')
      end
    end

    # Meta emits `(#131000) Something went wrong` and a few sibling codes
    # on transient issues (their brief downtime, quick rate blips). We
    # raise a specific exception so `SendReplyJob` can retry via Sidekiq,
    # instead of marking the message failed on the first miss.
    context 'when the error code is a documented Meta transient' do
      let(:error_response) do
        {
          'error' => {
            'message' => 'Something went wrong. Please try again.',
            'code' => 131_000
          }
        }
      end

      it 'raises Whatsapp::Providers::TransientError and leaves the message untouched' do
        raised = nil
        begin
          service.send(:handle_error, error_response_object, message)
        rescue Whatsapp::Providers::TransientError => e
          raised = e
        end

        expect(raised).not_to be_nil
        expect(raised.error_code).to eq(131_000)
        expect(raised.meta_message).to eq('Something went wrong. Please try again.')
        expect(message.reload.status).not_to eq('failed')
        expect(message.reload.external_error).to be_nil
      end
    end
  end

  describe 'CSAT template methods' do
    let(:mock_csat_template_service) { instance_double(Whatsapp::CsatTemplateService) }
    let(:expected_template_name) { "customer_satisfaction_survey_#{whatsapp_channel.inbox.id}" }
    let(:template_config) do
      {
        name: expected_template_name,
        language: 'en',
        category: 'UTILITY'
      }
    end

    before do
      allow(Whatsapp::CsatTemplateService).to receive(:new)
        .with(whatsapp_channel)
        .and_return(mock_csat_template_service)
    end

    describe '#create_csat_template' do
      it 'delegates to csat_template_service with correct config' do
        allow(mock_csat_template_service).to receive(:create_template)
          .with(template_config)
          .and_return({ success: true, template_id: '123' })

        result = service.create_csat_template(template_config)

        expect(mock_csat_template_service).to have_received(:create_template).with(template_config)
        expect(result).to eq({ success: true, template_id: '123' })
      end
    end

    describe '#delete_csat_template' do
      it 'delegates to csat_template_service with default template name' do
        allow(mock_csat_template_service).to receive(:delete_template)
          .with(expected_template_name)
          .and_return({ success: true })

        result = service.delete_csat_template

        expect(mock_csat_template_service).to have_received(:delete_template).with(expected_template_name)
        expect(result).to eq({ success: true })
      end

      it 'delegates to csat_template_service with custom template name' do
        custom_template_name = 'custom_csat_template'
        allow(mock_csat_template_service).to receive(:delete_template)
          .with(custom_template_name)
          .and_return({ success: true })

        result = service.delete_csat_template(custom_template_name)

        expect(mock_csat_template_service).to have_received(:delete_template).with(custom_template_name)
        expect(result).to eq({ success: true })
      end
    end

    describe '#get_template_status' do
      it 'delegates to csat_template_service with template name' do
        template_name = 'customer_survey_template'
        expected_response = { success: true, template: { status: 'APPROVED' } }
        allow(mock_csat_template_service).to receive(:get_template_status)
          .with(template_name)
          .and_return(expected_response)

        result = service.get_template_status(template_name)

        expect(mock_csat_template_service).to have_received(:get_template_status).with(template_name)
        expect(result).to eq(expected_response)
      end
    end

    describe 'csat_template_service memoization' do
      it 'creates and memoizes the csat_template_service instance' do
        allow(Whatsapp::CsatTemplateService).to receive(:new)
          .with(whatsapp_channel)
          .and_return(mock_csat_template_service)
        allow(mock_csat_template_service).to receive(:get_template_status)
          .and_return({ success: true })

        # Call multiple methods that use the service
        service.get_template_status('test1')
        service.get_template_status('test2')

        # Verify the service was only instantiated once
        expect(Whatsapp::CsatTemplateService).to have_received(:new).once
      end
    end
  end

  describe '#toggle_typing_status' do
    let(:conversation) { create(:conversation) }

    it 'calls messages endpoint with typing indicator for "conversation.typing_on"' do
      stub_request(:post, 'https://graph.facebook.com/v23.0/123456789/messages')
        .with(
          body: {
            messaging_product: 'whatsapp',
            message_id: message.source_id,
            status: 'read',
            typing_indicator: { type: 'text' }
          }.to_json
        )
        .to_return(status: 200, body: { success: true }.to_json, headers: response_headers)

      expect(service.toggle_typing_status(Events::Types::CONVERSATION_TYPING_ON, last_message: message)).to be(true)
    end

    it 'calls messages endpoint with typing indicator for "conversation.recording"' do
      stub_request(:post, 'https://graph.facebook.com/v23.0/123456789/messages')
        .with(
          body: {
            messaging_product: 'whatsapp',
            message_id: message.source_id,
            status: 'read',
            typing_indicator: { type: 'text' }
          }.to_json
        )
        .to_return(status: 200, body: { success: true }.to_json, headers: response_headers)

      expect(service.toggle_typing_status(Events::Types::CONVERSATION_RECORDING, last_message: message)).to be(true)
    end

    it 'does not call messages endpoint with typing indicator for "conversation.typing_off"' do
      expect(service.toggle_typing_status(Events::Types::CONVERSATION_TYPING_OFF, last_message: message)).to be(false)
    end

    it 'logs error on failure' do
      allow(Rails.logger).to receive(:error).with('Request failed')
      stub_request(:post, 'https://graph.facebook.com/v23.0/123456789/messages')
        .with(
          body: {
            messaging_product: 'whatsapp',
            message_id: message.source_id,
            status: 'read',
            typing_indicator: { type: 'text' }
          }.to_json
        )
        .to_return(status: 500, body: 'Request failed')

      service.toggle_typing_status(Events::Types::CONVERSATION_TYPING_ON, last_message: message)

      expect(Rails.logger).to have_received(:error)
    end
  end

  describe '#read_messages' do
    it 'calls messages endpoint to mark last message as read' do
      stub_request(:post, 'https://graph.facebook.com/v23.0/123456789/messages')
        .with(
          body: {
            messaging_product: 'whatsapp',
            message_id: message.source_id,
            status: 'read'
          }.to_json
        )
        .to_return(status: 200, body: { success: true }.to_json, headers: response_headers)

      messages = [create(:message), message]
      expect(service.read_messages(messages)).to be(true)
    end

    it 'logs error on failure' do
      allow(Rails.logger).to receive(:error).with('Request failed')
      stub_request(:post, 'https://graph.facebook.com/v23.0/123456789/messages')
        .with(
          body: {
            messaging_product: 'whatsapp',
            message_id: message.source_id,
            status: 'read'
          }.to_json
        )
        .to_return(status: 500, body: 'Request failed')

      service.read_messages([message])

      expect(Rails.logger).to have_received(:error)
    end
  end

  describe '#delete_template' do
    # WABA delete lives on v22 (bumped from long-deprecated v14) and,
    # when a template id is provided, passes it as hsm_id so Meta
    # accepts the surgical delete on tokens that reject the name-only
    # broad delete with #100.
    let(:delete_url) { 'https://graph.facebook.com/v22.0/123456789/message_templates' }

    it 'sends both name and hsm_id when a template_id is provided' do
      stub_request(:delete, delete_url).with(query: hash_including('name' => 'confirmacao_agenda', 'hsm_id' => '999')).to_return(status: 200,
                                                                                                                                 body: '{}')

      result = service.delete_template('confirmacao_agenda', template_id: '999')

      expect(result).to eq(success: true)
      expect(WebMock).to have_requested(:delete, delete_url)
        .with(query: hash_including('name' => 'confirmacao_agenda', 'hsm_id' => '999'))
    end

    it 'falls back to name-only when template_id is not provided' do
      stub_request(:delete, delete_url).with(query: { 'name' => 'confirmacao_agenda' }).to_return(status: 200, body: '{}')

      result = service.delete_template('confirmacao_agenda')

      expect(result).to eq(success: true)
    end

    it 'returns the Meta error text on permission failures' do
      stub_request(:delete, %r{https://graph.facebook.com/v22.0/123456789/message_templates})
        .to_return(status: 400,
                   body: { error: { code: 100, message: 'Need permission on either WhatsApp Business Account or owner/shared business' } }.to_json,
                   headers: response_headers)

      result = service.delete_template('confirmacao_agenda', template_id: '999')

      expect(result).to include(success: false, error_code: 100, error_message: /permission/)
    end
  end

  describe '#upload_template_header_media' do
    let(:app_id) { '1234567890' }
    let(:session_id) { 'upload:abc123' }
    let(:handle) { '4::aW1hZ2UvcG5n:ARZ...' }
    let(:file_io) { StringIO.new('binary-image-bytes') }

    before do
      allow(GlobalConfigService).to receive(:load).with('WHATSAPP_APP_ID', nil).and_return(app_id)
    end

    it 'runs the two-step resumable upload and returns the header_handle' do
      # Step 1: register the upload session — Meta returns a session id.
      # Step 2: upload the raw bytes to the returned session — Meta hands
      # back the `h` handle we forward to `create_template`.
      # WebMock matches headers with "at least this" semantics, so passing
      # only Authorization + file_offset suffices even if the client sets
      # additional default headers.
      stub_request(:post, "https://graph.facebook.com/v22.0/#{app_id}/uploads")
        .with(query: { file_name: 'logo.png', file_length: '123', file_type: 'image/png', access_token: 'test_key' })
        .to_return(status: 200, body: { id: session_id }.to_json, headers: response_headers)
      stub_request(:post, "https://graph.facebook.com/v22.0/#{session_id}")
        .with(headers: { 'Authorization' => 'OAuth test_key', 'file_offset' => '0' })
        .to_return(status: 200, body: { h: handle }.to_json, headers: response_headers)

      result = service.upload_template_header_media(file_io: file_io, file_name: 'logo.png', file_type: 'image/png', file_length: 123)

      expect(result).to eq(success: true, handle: handle)
    end

    it 'returns success:false when WHATSAPP_APP_ID is not configured' do
      allow(GlobalConfigService).to receive(:load).with('WHATSAPP_APP_ID', nil).and_return(nil)

      result = service.upload_template_header_media(file_io: file_io, file_name: 'logo.png', file_type: 'image/png', file_length: 123)

      expect(result[:success]).to be(false)
      expect(result[:error_message]).to match(/WHATSAPP_APP_ID/)
    end

    it 'surfaces Meta failure on the session step without touching the upload step' do
      stub_request(:post, %r{https://graph.facebook.com/v22.0/#{app_id}/uploads})
        .to_return(status: 400,
                   body: { error: { code: 100, message: 'file_type not supported', error_user_msg: 'Use JPG or PNG.' } }.to_json,
                   headers: response_headers)

      result = service.upload_template_header_media(file_io: file_io, file_name: 'logo.png', file_type: 'image/png', file_length: 123)

      expect(result).to include(success: false, error_code: 100, error_message: 'file_type not supported', error_details: 'Use JPG or PNG.')
      expect(WebMock).not_to have_requested(:post, %r{https://graph.facebook.com/v22.0/#{Regexp.escape(session_id)}})
    end

    it 'surfaces Meta failure on the upload step' do
      stub_request(:post, %r{https://graph.facebook.com/v22.0/#{app_id}/uploads})
        .to_return(status: 200, body: { id: session_id }.to_json, headers: response_headers)
      stub_request(:post, %r{https://graph.facebook.com/v22.0/#{Regexp.escape(session_id)}})
        .to_return(status: 500, body: { error: { code: 1, message: 'internal' } }.to_json, headers: response_headers)

      result = service.upload_template_header_media(file_io: file_io, file_name: 'logo.png', file_type: 'image/png', file_length: 123)

      expect(result).to include(success: false, error_code: 1, error_message: 'internal')
    end
  end

  describe '#send_reaction_message' do
    it 'calls messages endpoint to send reaction message' do
      message_with_reaction = create(:message, message_type: :outgoing, content: '👍', conversation: conversation,
                                               inbox: whatsapp_channel.inbox, content_attributes: { is_reaction: true, in_reply_to: message.id })

      stub_request(:post, 'https://graph.facebook.com/v23.0/123456789/messages')
        .with(
          body: {
            messaging_product: 'whatsapp',
            recipient_type: 'individual',
            to: '+123456789',
            type: 'reaction',
            reaction: {
              message_id: message.source_id,
              emoji: '👍'
            }
          }.to_json
        )
        .to_return(status: 200, body: whatsapp_response.to_json, headers: response_headers)

      expect(service.send_message('+123456789', message_with_reaction)).to eq 'message_id'
    end
  end
end
