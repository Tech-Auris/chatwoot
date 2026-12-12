require 'administrate/field/base'

# One inbox id, picked from the inboxes of the record's account. The form
# switches the inbox list when the account changes.
class AccountInboxField < InboxIdsField
  def self.permitted_attribute(attr, _options = nil)
    attr
  end

  def to_s
    super.presence || (data.present? ? "##{data}" : '')
  end

  # A legacy inbox out of the account stays as an option so saving another
  # field doesn't wipe it.
  def options
    options = super
    return options if data.blank? || options.any? { |_label, id| id.to_s == data.to_s }

    options << ["#{self} (valor atual, fora da lista)", data]
  end

  def required?
    true
  end
end
