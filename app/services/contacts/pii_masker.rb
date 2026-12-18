# Masks the patient's personal data in what the server hands to a member without
# `contacts.view_pii` (the restricted user): API responses (MasksContactPii) and realtime
# payloads (ActionCableBroadcastJob). The database, the AI, n8n and webhooks keep the real data.
#
# - phone and e-mail keys, anywhere: country code + last 4 digits, first letter of the e-mail;
# - identifier, source_id (the phone or e-mail on a channel) and the patient's CPF and birth date,
#   anywhere but in a message, and the patient's AI notes, social name, address and alerts (in a patient object): hidden;
# - custom attributes the account marks as sensitive: hidden;
# - name and photo, only in contact and patient objects (`type: 'contact'` / `'patient'`, whose name is `full_name` or
#   `display_name`) and in `contact_name` /
#   `contact_thumbnail`: "Maria S." and a blurred photo served by ContactAvatarPreviewsController.
class Contacts::PiiMasker
  PERMISSION = 'contacts.view_pii'.freeze
  PHONE_KEYS = %w[phone_number phone contact_phone contact_phone_number inbox_phone_number].freeze
  EMAIL_KEYS = %w[email e-mail contact_email recipient_email submitted_email].freeze
  HIDDEN_KEYS = %w[identifier source_id contact_identifier cpf birth_date].freeze
  PATIENT_HIDDEN_KEYS = %w[info social_name zip_code street address_number complement neighborhood city state alerts].freeze
  PHOTO_KEYS = %w[thumbnail avatar_url avatar].freeze
  FIELD_KEYS = (PHONE_KEYS + EMAIL_KEYS + HIDDEN_KEYS).freeze
  NAME_PARTICLES = %w[de da do dos das e].freeze
  HIDDEN = '•••••'.freeze

  class << self
    def restricted?(account_user)
      account_user.present? && !FeatureAccess.new(account_user.account).allows?(account_user, PERMISSION)
    end

    # Pubsub tokens of the account's restricted users. Only access profiles restrict anyone. A professional
    # login gets no account events at all, not even masked.
    def restricted_tokens(account)
      return [] unless AccessProfile.in_effect?(account)

      feature_access = FeatureAccess.new(account)
      account.account_users.where.not(role: %i[administrator professional]).includes(:user, :access_profile)
             .reject { |account_user| feature_access.allows?(account_user, PERMISSION) }.map { |account_user| account_user.user.pubsub_token }
    end

    def avatar_verifier
      @avatar_verifier ||= ActiveSupport::MessageVerifier.new(
        Rails.application.key_generator.generate_key('contact_avatar_preview'), url_safe: true
      )
    end

    def blurred_avatar_url(contact_id)
      "#{ENV.fetch('FRONTEND_URL', '')}/contact_avatars/#{avatar_verifier.generate(contact_id.to_i)}"
    end

    def mask_phone(value)
      digits = value.to_s.gsub(/\D/, '')
      return HIDDEN if digits.length < 4

      country = digits.length > 11 ? "+#{digits[0, digits.length - 11]} " : ''
      "#{country}•• •••••-#{digits[-4..]}"
    end

    def mask_email(value)
      "#{value.to_s.strip[0]}•••••@•••••"
    end

    def mask_name(value)
      text = value.to_s.strip
      return mask_email(text) if text.include?('@')
      return mask_phone(text) if text.match?(/\A[\d\s()+\-.]+\z/) && text.count('0-9') >= 4

      first, *rest = text.split(/\s+/)
      last = rest.reject { |word| NAME_PARTICLES.include?(word.downcase) }.last
      last ? "#{first} #{last[0].upcase}." : text
    end
  end

  def initialize(account)
    @sensitive_keys = account.custom_attribute_definitions.where(sensitive: true).pluck(:attribute_key)
  end

  def mask(value)
    case value
    when Hash then mask_hash(value)
    when Array then value.map { |item| mask(item) }
    else value
    end
  end

  private

  def mask_hash(hash)
    type = hash.with_indifferent_access[:type]
    contact = %w[contact patient].include?(type)
    message = hash.with_indifferent_access.key?(:message_type)
    hash.to_h do |key, value|
      next [key, HIDDEN] if type == 'patient' && PATIENT_HIDDEN_KEYS.include?(key.to_s) && value.present?

      [key, mask_entry(key.to_s, value, hash, contact: contact, message: message)]
    end
  end

  def mask_entry(key, value, hash, contact:, message:)
    return mask_custom_attributes(value) if key == 'custom_attributes'
    return mask(value) unless value.is_a?(String) && value.present?
    return mask_field(key, value, message) if FIELD_KEYS.include?(key)
    return self.class.mask_name(value) if name_key?(key, contact)
    return blurred_photo(hash, contact) if photo_key?(key, contact)

    value
  end

  def name_key?(key, contact)
    key == 'contact_name' || (contact && %w[name full_name display_name].include?(key))
  end

  def photo_key?(key, contact)
    key == 'contact_thumbnail' || (contact && PHOTO_KEYS.include?(key))
  end

  def mask_field(key, value, message)
    return self.class.mask_phone(value) if PHONE_KEYS.include?(key)
    return self.class.mask_email(value) if EMAIL_KEYS.include?(key)

    message ? value : HIDDEN
  end

  def mask_custom_attributes(attributes)
    return mask(attributes) unless attributes.is_a?(Hash)

    attributes.to_h { |key, value| [key, @sensitive_keys.include?(key.to_s) && value.present? ? HIDDEN : mask(value)] }
  end

  # The contact's own photo, or `contact_thumbnail` next to a `contact_id`.
  def blurred_photo(hash, contact)
    contact_id = hash.with_indifferent_access[contact ? :id : :contact_id]
    contact_id.present? ? self.class.blurred_avatar_url(contact_id) : ''
  end
end
