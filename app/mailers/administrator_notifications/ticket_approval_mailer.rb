# Tells the account's approvers (holders of `tickets.approve`, administrators included) that a ticket
# of the team is waiting for them in Meus Tickets before it goes to Auris.
class AdministratorNotifications::TicketApprovalMailer < AdministratorNotifications::BaseMailer
  def pending_approval(ticket)
    recipients = Ticket.approvers_for(ticket.account).where.not(id: ticket.user_id).pluck(:email)
    return if recipients.blank?

    subject = I18n.t('mailer.administrator_notifications.ticket_approval.pending_approval.subject', id: ticket.display_id)
    meta = {
      'ticket_id' => ticket.display_id,
      'author' => ticket.user&.name.to_s,
      'problem' => ticket.relatar_problema
    }
    send_notification(subject, to: recipients, action_url: "#{ENV.fetch('FRONTEND_URL', nil)}/app/accounts/#{ticket.account_id}/tickets", meta: meta)
  end
end
