class AppointmentPolicy < ApplicationPolicy
  def pending_attendance?
    @account_user.administrator? || @account_user.manager? || @account_user.agent?
  end

  def pending_confirmation?
    pending_attendance?
  end
end
