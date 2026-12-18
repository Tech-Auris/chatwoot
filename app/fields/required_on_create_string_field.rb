require 'administrate/field/string'

# A text input marked required (red asterisk) on the "new" form only, for a
# presence validation that runs on creation (see Account, :super_admin_create).
class RequiredOnCreateStringField < Administrate::Field::String
  def self.field_type
    'string'
  end

  def required?
    !resource.persisted?
  end
end
