require 'rails_helper'

RSpec.describe 'Tracked link redirect', type: :request do
  let(:link) { create(:tracked_link, message_text: 'Olá! Quero agendar.') }
  let(:browser) { { 'User-Agent' => 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) Mobile/15E148 Safari/604.1' } }

  it 'records the click with the url params and redirects to the inbox WhatsApp with the message and the code' do
    get "/w/#{link.slug}", params: { gclid: 'abc', utm_source: 'site', other: 'x' }, headers: browser

    phone = link.inbox.channel.phone_number.delete('+')
    expect(response).to have_http_status(:found)
    expect(response.location).to eq("https://wa.me/#{phone}?text=#{ERB::Util.url_encode("Olá! Quero agendar. (cód. #{link.code})")}")
    click = link.clicks.last
    expect(click.params).to eq('gclid' => 'abc', 'utm_source' => 'site')
    expect(click).to have_attributes(account_id: link.account_id, inbox_id: link.inbox_id, conversation_id: nil)
    expect(click.ip_hash).to be_present
  end

  it 'does not count link preview bots' do
    expect do
      get "/w/#{link.slug}", headers: { 'User-Agent' => 'WhatsApp/2.23.20.0 A' }
      get "/w/#{link.slug}", headers: { 'User-Agent' => 'facebookexternalhit/1.1' }
    end.not_to change(TrackedLinkClick, :count)

    expect(response).to have_http_status(:found)
  end

  it 'keeps redirecting and counting clicks for a deactivated link' do
    link.update!(active: false)

    expect { get "/w/#{link.slug}", headers: browser }.to change(link.clicks, :count).by(1)
    expect(response).to have_http_status(:found)
  end

  it 'returns 404 for an unknown slug' do
    get '/w/zzzzzz', headers: browser

    expect(response).to have_http_status(:not_found)
  end
end
