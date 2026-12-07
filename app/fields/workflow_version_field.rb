require 'administrate/field/base'

# The n8n `7. Confirmacoes` flow version of a reminder row, picked from
# `SecretaryConfirmation::WORKFLOW_VERSIONS`. A legacy value out of the list
# stays as an option so saving another field doesn't wipe it.
class WorkflowVersionField < Administrate::Field::Base
  VERSIONS = SecretaryConfirmation::WORKFLOW_VERSIONS

  def to_s
    VERSIONS.fetch(data, data)
  end

  def options
    options = VERSIONS.map { |value, label| [label, value.to_s] }
    VERSIONS.key?(data) ? options : options << ["#{data} (valor atual, fora da lista)", data]
  end

  def required?
    true
  end
end
