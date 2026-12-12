require 'rails_helper'

RSpec.describe Whatsapp::OutboundMessenger do
  let(:account) { create(:account) }
  let(:inbox) do
    create(:channel_whatsapp, account: account, provider: 'baileys', sync_templates: false, validate_provider_config: false).inbox
  end

  def send_to(phone, content = 'Olá!', name: 'Roberto Lima')
    described_class.new(inbox: inbox, phone: phone, name: name, content: content).perform
  end

  before do
    allow(Whatsapp::CanonicalPhoneResolverService).to receive(:new)
      .and_return(instance_double(Whatsapp::CanonicalPhoneResolverService, lookup: nil))
  end

  it 'creates the contact from a typed phone, opens a conversation and sends' do
    conversation = send_to('(11) 91234-5678')

    expect(conversation.contact).to have_attributes(name: 'Roberto Lima', phone_number: '+5511912345678')
    expect(conversation.messages.last).to have_attributes(content: 'Olá!', message_type: 'outgoing')
  end

  it 'reuses the contact saved without the 9th digit and its open conversation' do
    existing = create(:contact, account: account, phone_number: '+551112345678')
    first = send_to('+55 11 91234-5678')

    expect(first.contact).to eq(existing)
    expect(send_to('11912345678', 'De novo').id).to eq(first.id)
  end

  it 'refuses a phone without digits' do
    expect { send_to('') }.to raise_error(described_class::MissingPhone)
  end

  it 'normalizes Brazilian numbers and lists both ways of writing a mobile' do
    expect(described_class.normalize('(11) 91234-5678')).to eq('5511912345678')
    expect(described_class.variants('5511912345678')).to eq(%w[5511912345678 551112345678])
    expect(described_class.variants('551112345678')).to eq(%w[551112345678 5511912345678])
  end
end
