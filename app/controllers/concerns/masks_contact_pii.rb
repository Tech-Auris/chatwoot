# Masks the patient's personal data in every JSON response of the account API for a member without
# `contacts.view_pii`, so new endpoints are covered without touching their views (Contacts::PiiMasker).
module MasksContactPii
  extend ActiveSupport::Concern

  included do
    after_action :mask_contact_pii
  end

  private

  def mask_contact_pii
    return unless Current.user.is_a?(User) && response.media_type == 'application/json' && response.body.present?
    return unless Contacts::PiiMasker.restricted?(Current.account_user)

    response.body = Contacts::PiiMasker.new(Current.account).mask(JSON.parse(response.body)).to_json
  end

  def contact_pii_restricted?
    Current.user.is_a?(User) && Contacts::PiiMasker.restricted?(Current.account_user)
  end
end
