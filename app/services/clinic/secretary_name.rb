# The secretary's name is one for the whole account: the clinic AI assistant's (AccountAiProfile#assistant_name,
# what n8n puts in the prompt and Configurações › Clínica › Assistente IA edits) and the secretary of the
# Clínica virtual. The profile holds it. The Clínica virtual editor only keeps its own copy in the layout
# (`team.secretary.name`) while the account has no AI profile; once it has one, a name typed there goes to the profile.
class Clinic::SecretaryName
  PERSONA = 'secretary'.freeze

  def initialize(account)
    @account = account
  end

  def name
    @account.account_ai_profile&.assistant_name.presence || @account.virtual_clinic_layout&.team_name(PERSONA)
  end

  # From Configurações › Clínica › Assistente IA: on the profile, created if the account has none yet.
  def update!(name)
    (@account.account_ai_profile || @account.build_account_ai_profile).update!(assistant_name: name.strip)
  end

  # A layout about to be saved from the Clínica virtual: its secretary name moves to the profile, if there is one.
  def take_from_layout!(layout)
    name = layout.dig('team', PERSONA, 'name')
    return layout if name.blank? || @account.account_ai_profile.nil?

    @account.account_ai_profile.update!(assistant_name: name.strip) unless name.strip == @account.account_ai_profile.assistant_name
    layout.deep_dup.tap { |copy| copy['team'][PERSONA].delete('name') }
  end

  # The layout sent to the Clínica virtual editor shows the profile's name in the secretary's seat.
  def fill_layout(layout)
    return layout unless layout&.dig('team', PERSONA).is_a?(Hash) && @account.account_ai_profile&.assistant_name.present?

    layout.deep_dup.tap { |copy| copy['team'][PERSONA]['name'] = @account.account_ai_profile.assistant_name }
  end
end
