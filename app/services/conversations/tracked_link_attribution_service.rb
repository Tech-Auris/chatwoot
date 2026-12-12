# Gives a conversation the origem and campaign of a TrackedLink when the first
# message the lead sends carries the link's code — the `(cód. K7Q2M)` the
# redirect appends to the pre-filled WhatsApp text. Runs before
# Contacts::OriginAttributionService, so a code beats gclid / CTWA in the same
# message: it is the origin the clinic configured explicitly.
#
# No code (the lead deleted it), a code of another inbox or account, or a
# deactivated link: nothing happens and the regular origin rules apply. There
# is no time-based match on the click yet.
#
# First touch, like the rest of the origin capture: a conversation that already
# has an origem (ad, manual, internal campaign) keeps it, and an existing
# `campaign_referral` is never overwritten.
class Conversations::TrackedLinkAttributionService
  CODE_REGEX = /c[óo]d\.?\s*([A-Z2-9]{5})\b/i

  pattr_initialize [:inbox!, :conversation!, :message_body]

  def perform
    return if conversation.origem.present?
    return unless first_incoming_message?

    link = matching_link
    return if link.nil?

    click = link.clicks.unmatched.where(inbox_id: inbox.id).order(created_at: :desc).first
    conversation.update!(origem: link.origem)
    ::Conversations::CampaignReferralAttributionService.new(conversation: conversation, referral: referral_for(link, click)).perform
    click&.update!(conversation_id: conversation.id)
  end

  private

  def first_incoming_message?
    conversation.messages.incoming.limit(2).count == 1
  end

  def matching_link
    code = message_body.to_s[CODE_REGEX, 1]
    return if code.blank?

    inbox.tracked_links.active.find_by(account_id: inbox.account_id, code: code.upcase)
  end

  def referral_for(link, click)
    {
      source_type: 'tracked_link',
      source_id: link.source_id,
      tracked_link_id: link.id,
      title: link.name,
      campaign_name: link.campaign_name,
      captured_at: (click&.created_at || Time.current).to_i
    }.merge(click&.params.to_h.slice(*TrackedLinkClick::PARAM_KEYS))
  end
end
