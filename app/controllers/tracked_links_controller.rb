# Public short link `/w/:slug` a clinic publishes on its landing page, site or
# bio. No login: records the click (link previews from WhatsApp, Facebook,
# Google, Slack… are not counted) and sends the lead to the inbox's WhatsApp
# with the pre-filled message and the link's code. A deactivated link keeps
# redirecting so printed / published material doesn't break.
class TrackedLinksController < ActionController::Base # rubocop:disable Rails/ApplicationController
  BOT_USER_AGENT = /bot|crawl|spider|preview|facebookexternalhit|facebookcatalog|whatsapp|slack|telegram|discord|skype|embedly|
                    pinterest|vkshare|google-|lighthouse|headless|curl|wget|python/ix

  def show
    link = TrackedLink.find_by(slug: params[:slug].to_s.downcase)
    return head(:not_found) if link.nil?

    record_click(link) unless bot?
    redirect_to link.whatsapp_url, allow_other_host: true, status: :found
  end

  private

  def bot?
    request.user_agent.blank? || request.user_agent.match?(BOT_USER_AGENT)
  end

  def record_click(link)
    link.clicks.create!(
      account_id: link.account_id,
      inbox_id: link.inbox_id,
      params: request.query_parameters.slice(*TrackedLinkClick::PARAM_KEYS).transform_values { |value| value.to_s.first(255) },
      user_agent: request.user_agent.first(255),
      ip_hash: Digest::SHA256.hexdigest("#{request.remote_ip}#{Rails.application.secret_key_base}")
    )
  end
end
