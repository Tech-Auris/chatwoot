# The clinic's agenda read live from the ERP or calendar it schedules in, for
# the Gestão → Agenda screen. Nothing is copied into our database: each source
# asks its ERP for the period on screen, with a short cache so going back and
# forth between days doesn't call the ERP on every click.
#
# A source takes the account's integration (the `account_integrations` row of
# the account's ERP) and answers in the same shape for every ERP:
#
#   professionals          => [{ id:, name: }]
#   appointments(from, to) => [{ id:, starts_at:, ends_at:, patient_name:,
#                                professional_id:, professional_name:,
#                                procedure_name:, status: }]
#
# `agenda` adds `auris_conversation_id` to each appointment: the conversation
# of the patient when the AI booked it (a row in `appointments` with the same
# ERP and id), nil otherwise. Read on every request, outside the cache, so the
# badge shows as soon as the AI books.
#
# `from` and `to` are dates (both included), times are ISO 8601 and `status` is
# one of STATUSES. A failure talking to the ERP raises Error with a message the
# screen can show. A source that couldn't fill everything in time (patient
# names looked up one by one, say) answers `complete?` false, and the screen
# asks again to fill the rest; each source caches what it reads from its ERP.
class Agenda::Source
  class Error < StandardError; end

  STATUSES = %w[scheduled confirmed rescheduled waiting in_progress attended no_show canceled].freeze
  MAX_DAYS = 7
  # The source class of each ERP that has one, by `erp_sources` id.
  SOURCES = { 1 => 'Agenda::Sources::GoogleCalendar', 2 => 'Agenda::Sources::Erp2' }.freeze

  attr_reader :integration

  # Only for the accounts with the Prontuário menu released (`management_menu_enabled`).
  # Without an ERP or calendar the screen can read, the agenda is the AI's own
  # bookings (Agenda::Sources::Bookings).
  def self.for(account)
    return unless account.management_menu_enabled?

    source = SOURCES[account.erp_source_id]
    integration = source && account.account_integrations.find_by(erp_source_id: account.erp_source_id)
    integration ? source.constantize.new(integration) : Agenda::Sources::Bookings.new(account)
  end

  def self.available?(account)
    account.management_menu_enabled?
  end

  def initialize(integration)
    @integration = integration
  end

  # On the Padrão plan the Agenda's own bookings, blocks and units join in (Agenda::NativeLayer).
  def agenda(from, to)
    appointments = with_auris(appointments(from, to))
    result = { professionals: professionals, appointments: appointments, complete: complete? }
    account = integration.account
    account.erp_enabled? ? Agenda::NativeLayer.new(account).apply(result, from, to, external: true) : result
  end

  def professionals
    raise NotImplementedError
  end

  def appointments(_from, _to)
    raise NotImplementedError
  end

  def complete?
    true
  end

  private

  def with_auris(appointments)
    booked = Appointment.where(account_id: integration.account_id, erp_source_id: integration.erp_source_id,
                               external_id: appointments.pluck(:id))
                        .joins(:conversation).pluck(:external_id, 'conversations.display_id').to_h
    appointments.map { |appointment| appointment.merge(auris_conversation_id: booked[appointment[:id]]) }
  end

  # Saving the integration (a new token, say) starts a fresh cache.
  def cached(*key, expires_in:, &)
    Rails.cache.fetch(['agenda', integration.id, integration.updated_at.to_i, *key], expires_in: expires_in, &)
  end
end
