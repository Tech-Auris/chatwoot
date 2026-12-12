# The blurred photo the restricted user sees in place of the patient's photo. The token is signed and
# only ever maps to this tiny variant, so neither the original file nor its blob id reaches them.
class ContactAvatarPreviewsController < ApplicationController
  def show
    contact_id = Contacts::PiiMasker.avatar_verifier.verified(params[:token])
    contact = Contact.find_by(id: contact_id)
    return head :not_found unless contact&.avatar&.attached? && contact.avatar.variable?

    expires_in 1.day
    send_data contact.avatar.variant(resize_to_fill: [12, 12], format: :png).processed.download, type: 'image/png', disposition: 'inline'
  end
end
