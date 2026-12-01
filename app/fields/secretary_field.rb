require 'administrate/field/base'

# "Secretária" block of the Super Admin account form: version, LLM, inboxes
# and Simulador version. Rendered by the AccountSecretary Vue
# component and saved by AccountsController#update.
class SecretaryField < Administrate::Field::Base
  def to_s
    data&.secretary_version&.name.to_s
  end
end
