require 'administrate/field/email'

# An email input marked required (red asterisk) on the "new" form only, for a
# presence validation that runs on creation (see Account, :super_admin_create).
class RequiredOnCreateEmailField < Administrate::Field::Email
  def self.field_type
    'email'
  end

  def required?
    !resource.persisted?
  end
end
