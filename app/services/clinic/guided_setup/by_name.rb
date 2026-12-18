# The guided setup works by name, like the Dashboard: the same item in several units is found by its
# name (case-insensitive, or the name it had before a rename) and is deactivated, never deleted.
module Clinic::GuidedSetup::ByName
  private

  def find_by_name(scope, *names)
    names.compact_blank.each do |name|
      found = scope.find_by('lower(name) = ?', name.strip.downcase)
      return found if found
    end
    nil
  end

  def marked?(item, unit)
    Array(item[:unit_ids]).map(&:to_i).include?(unit.id)
  end

  def deactivate(scope)
    scope.find_each { |record| record.update!(active: false) }
  end
end
