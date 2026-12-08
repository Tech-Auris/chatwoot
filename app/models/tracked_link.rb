# A short WhatsApp link a clinic publishes outside the ads (landing page, site,
# Instagram bio, Google Meu Negócio). Opening `/w/<slug>` records a click and
# redirects to the inbox's WhatsApp with the pre-filled message plus
# `(cód. <code>)`; when the lead sends that code in the first message of a new
# conversation, Conversations::TrackedLinkAttributionService gives the
# conversation the link's origem and campaign.
class TrackedLink < ApplicationRecord
  SLUG_ALPHABET = ('a'..'z').to_a + ('2'..'7').to_a
  # No 0/O/1/I so the lead can't mistype it if they retype the message.
  CODE_ALPHABET = (('A'..'Z').to_a - %w[O I]) + ('2'..'9').to_a
  CODE_LENGTH = 5
  SLUG_LENGTH = 6

  belongs_to :account
  belongs_to :inbox
  belongs_to :created_by, class_name: 'User', optional: true
  has_many :clicks, class_name: 'TrackedLinkClick', dependent: :delete_all

  validates :name, :message_text, presence: true
  validates :origem, inclusion: { in: ::Contacts::OriginAttributionService::OPTIONS }
  validates :slug, presence: true, uniqueness: true
  validates :code, presence: true, uniqueness: { scope: :account_id }
  validate :inbox_is_whatsapp

  before_validation :generate_slug, :generate_code, on: :create

  scope :active, -> { where(active: true) }

  def source_id
    "tl_#{id}"
  end

  def url
    "#{ENV.fetch('FRONTEND_URL', '')}/w/#{slug}"
  end

  def whatsapp_url
    phone = inbox.channel.phone_number.to_s.gsub(/\D/, '')
    "https://wa.me/#{phone}?text=#{ERB::Util.url_encode("#{message_text} (cód. #{code})")}"
  end

  private

  def generate_slug
    self.slug ||= loop do
      candidate = Array.new(SLUG_LENGTH) { SLUG_ALPHABET.sample(random: SecureRandom) }.join
      break candidate unless self.class.exists?(slug: candidate)
    end
  end

  def generate_code
    self.code ||= loop do
      candidate = Array.new(CODE_LENGTH) { CODE_ALPHABET.sample(random: SecureRandom) }.join
      break candidate unless self.class.exists?(account_id: account_id, code: candidate)
    end
  end

  def inbox_is_whatsapp
    return if inbox.blank? || (inbox.whatsapp? && inbox.account_id == account_id)

    errors.add(:inbox, :invalid)
  end
end
