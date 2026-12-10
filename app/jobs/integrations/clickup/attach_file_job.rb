# Uploads one of a ticket's attachments to its ClickUp task. Enqueued by
# `CreateTaskJob` once the task exists, so a ticket waiting for approval (or
# rejected) never sends its files to Auris. After the upload the local copy
# is purged — ClickUp is the canonical store.
class Integrations::Clickup::AttachFileJob < ApplicationJob
  queue_as :low

  MAX_ATTEMPTS = 5
  FAILURE_BACKOFF = [2.minutes, 10.minutes, 30.minutes, 2.hours, 6.hours].freeze

  def perform(ticket_id, attachment_id, attempt = 0)
    ticket = Ticket.find_by(id: ticket_id)
    attachment = ticket&.attachments&.find_by(id: attachment_id)
    return if attachment.nil? || !ticket.sync_synced?

    upload(ticket, attachment)
  rescue Integrations::Clickup::Client::Unauthorized
    log_orphan(ticket, attachment)
  rescue Integrations::Clickup::Client::Error, StandardError => e
    handle_transient_failure(ticket, attachment, attempt, e)
  end

  private

  def upload(ticket, attachment)
    attachment.blob.open do |io|
      Integrations::Clickup::Client.new.upload_attachment(ticket.clickup_task_id, io: io, filename: attachment.filename.to_s)
    end
    attachment.purge_later
  end

  def handle_transient_failure(ticket, attachment, attempt, error)
    Rails.logger.warn("[ClickUp] attach retry ticket=#{ticket&.id} attempt=#{attempt} err=#{error.message}")
    return log_orphan(ticket, attachment) if attempt + 1 >= MAX_ATTEMPTS

    wait = FAILURE_BACKOFF[attempt] || FAILURE_BACKOFF.last
    self.class.set(wait: wait).perform_later(ticket.id, attachment.id, attempt + 1)
  end

  # A file that never made it to ClickUp is dead weight — the operator cannot
  # resend it from the UI. Log so we notice and drop the file.
  def log_orphan(ticket, attachment)
    Rails.logger.error("[ClickUp] orphan attachment ticket=#{ticket&.id} attachment=#{attachment&.id}")
    attachment&.purge_later
  end
end
