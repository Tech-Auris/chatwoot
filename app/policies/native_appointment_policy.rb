# The Agenda's own bookings and blocks (Prontuário Auris, Padrão plan): creating, editing,
# changing the status and blocking time need `account.erp_enabled?`; the Free plan gets 403.
# Administrators, managers and agents run the whole agenda. An appointment mirrored from the
# clinic's external ERP (`erp_source_id`) is read only on every plan: the clinic's system rules it.
# The sync endpoints (funnel move, conversations/:id/appointments) don't go through here, so the
# n8n sweep and the Agenda Agent keep writing on Free accounts.
#
# A professional login (role `professional`) only acts on their own agenda: changes the status
# of their own appointments (the actions ProfessionalAccess lets through: confirm, attend, no-show)
# and blocks and unblocks their own time. Booking stays with the reception.
class NativeAppointmentPolicy < ApplicationPolicy
  def index?
    account_user.present?
  end

  def create?
    return false unless padrao?
    return true unless account_user.professional?

    record == ScheduleBlock || own?
  end

  def update?
    padrao? && !(record.is_a?(Appointment) && record.mirrored?) && (!account_user.professional? || own?)
  end

  def destroy?
    update?
  end

  private

  def padrao?
    account_user.present? && account.erp_enabled?
  end

  def own?
    professional = account_user.linked_professional
    professional.present? && record.respond_to?(:professional_id) && record.professional_id == professional.id
  end
end
