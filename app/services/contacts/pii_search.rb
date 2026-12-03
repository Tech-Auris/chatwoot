# Contact search for the restricted user (no `contacts.view_pii`): the name as usual, but the phone and
# the e-mail only by the whole value, so partial searches can't rebuild a number digit by digit.
module Contacts::PiiSearch
  MIN_PHONE_DIGITS = 10

  # [sql, binds] for `where`, on the `contacts` table.
  def self.condition(query)
    query = query.to_s.strip
    ['contacts.name ILIKE :search OR LOWER(contacts.email) = :email OR contacts.phone_number IN (:phones)',
     { search: "%#{query}%", email: query.downcase, phones: phones(query) }]
  end

  def self.phones(query)
    digits = query.gsub(/\D/, '')
    return [''] if digits.length < MIN_PHONE_DIGITS || query.match?(/[[:alpha:]@]/)

    ["+#{digits}", "+55#{digits}"]
  end
end
