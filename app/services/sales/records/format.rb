# Shared shapes of the hiring records answers: times on the Brasília clock and
# money both as cents and as reais, ready to read.
module Sales::Records::Format
  TIME_ZONE = 'America/Sao_Paulo'.freeze
  # A provider that failed: the answer carries what the database has and says
  # so, instead of an empty list that reads as "no charge".
  UNAVAILABLE = 'indisponivel'.freeze

  module_function

  def time(value)
    value&.in_time_zone(TIME_ZONE)&.iso8601
  end

  def money(cents)
    return if cents.nil?

    reais = ActiveSupport::NumberHelper.number_to_currency(cents.to_i / 100.0, unit: 'R$ ', separator: ',', delimiter: '.')
    { cents: cents.to_i, formatted: reais }
  end
end
