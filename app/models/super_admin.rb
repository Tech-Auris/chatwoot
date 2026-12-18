# == Schema Information
#
# Table name: users
#
#  id                     :integer          not null, primary key
#  availability           :integer          default("online")
#  confirmation_sent_at   :datetime
#  confirmation_token     :string
#  confirmed_at           :datetime
#  consumed_timestep      :integer
#  current_sign_in_at     :datetime
#  current_sign_in_ip     :string
#  custom_attributes      :jsonb
#  display_name           :string
#  email                  :string
#  encrypted_password     :string           default(""), not null
#  last_seen_release_tag  :string
#  last_sign_in_at        :datetime
#  last_sign_in_ip        :string
#  message_signature      :text
#  name                   :string           not null
#  otp_backup_codes       :text
#  otp_required_for_login :boolean          default(FALSE), not null
#  otp_secret             :string
#  provider               :string           default("email"), not null
#  pubsub_token           :string
#  remember_created_at    :datetime
#  reset_password_sent_at :datetime
#  reset_password_token   :string
#  sign_in_count          :integer          default(0), not null
#  super_admin_role       :string
#  tokens                 :json
#  type                   :string
#  ui_settings            :jsonb
#  uid                    :string           default(""), not null
#  unconfirmed_email      :string
#  created_at             :datetime         not null
#  updated_at             :datetime         not null
#
# Indexes
#
#  idx_users_name_unaccent_trgm           (f_unaccent((name)::text) gin_trgm_ops) USING gin
#  index_users_on_email                   (email)
#  index_users_on_otp_required_for_login  (otp_required_for_login)
#  index_users_on_otp_secret              (otp_secret) UNIQUE
#  index_users_on_pubsub_token            (pubsub_token) UNIQUE
#  index_users_on_reset_password_token    (reset_password_token) UNIQUE
#  index_users_on_uid_and_provider        (uid,provider) UNIQUE
#
class SuperAdmin < User
  # What a super admin is allowed to reach in the console.
  #
  # `financial` exists so the finance team can work on the Financeiro section
  # without being handed the rest of the console — accounts, users, inboxes and
  # every instance-wide setting. Anything other than the roles below (including
  # nil, which is every super admin that already exists) means the full console.
  FINANCIAL_ROLE = 'financial'.freeze
  COMMERCIAL_ROLE = 'commercial'.freeze
  # The legal team reads the hiring records (terms acceptances, contracts) and
  # the terms audit on the console, and nothing else.
  LEGAL_ROLE = 'legal'.freeze
  ROLES = [FINANCIAL_ROLE, COMMERCIAL_ROLE, LEGAL_ROLE].freeze

  def financial_only?
    super_admin_role == FINANCIAL_ROLE
  end

  # Sales works on proposals and reservations; the rest of the console —
  # accounts, users, inboxes, instance settings — stays out of reach.
  def commercial_only?
    super_admin_role == COMMERCIAL_ROLE
  end

  def legal_only?
    super_admin_role == LEGAL_ROLE
  end

  def restricted?
    ROLES.include?(super_admin_role)
  end
end
