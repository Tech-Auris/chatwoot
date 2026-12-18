# The Agenda's own bookings and blocks (Prontuário Auris, Padrão plan): creating, editing,
# changing the status and blocking time need `account.erp_enabled?`; the Free plan gets 403.
# Administrators, managers and agents run the whole agenda. An appointment mirrored from the
# clinic's external ERP (`erp_source_id`) is read only on every plan: the clinic's system rules it.
# The sync endpoints (funnel move, conversations/:id/appointments) don't go through here, so the
# n8n sweep and the Agenda Agent keep writing on Free accounts.
class NativeAppointmentPolicy < ApplicationPolicy
  def index?
    account_user.present?
  end

  def create?
    account_user.present? && account.erp_enabled?
  end

  def update?
    create? && !(record.is_a?(Appointment) && record.mirrored?)
  end

  def destroy?
    update?
  end
end
