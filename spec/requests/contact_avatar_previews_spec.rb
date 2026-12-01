require 'rails_helper'

RSpec.describe 'Contact avatar previews', type: :request do
  let(:contact) { create(:contact) }

  it 'serves a tiny blurred copy of the photo for a valid token' do
    contact.avatar.attach(io: Rails.root.join('spec/assets/avatar.png').open, filename: 'avatar.png', content_type: 'image/png')
    # libvips is in the production image, not necessarily on a dev machine.
    variant = instance_double(ActiveStorage::VariantWithRecord, processed: instance_double(ActiveStorage::VariantWithRecord, download: 'tiny'))
    allow_any_instance_of(ActiveStorage::Blob).to receive(:variant).with(resize_to_fill: [12, 12], format: :png).and_return(variant) # rubocop:disable RSpec/AnyInstance

    get "/contact_avatars/#{Contacts::PiiMasker.avatar_verifier.generate(contact.id)}"

    expect(response).to have_http_status(:success)
    expect(response.media_type).to eq('image/png')
    expect(response.body).to eq('tiny')
  end

  it 'refuses a forged token' do
    get "/contact_avatars/#{contact.id}"

    expect(response).to have_http_status(:not_found)
  end
end
