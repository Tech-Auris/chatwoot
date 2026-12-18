# Writes one line of the Auris Agents audit trail (VirtualClinicAuditLog):
# `user` or `agent_key` (who), `subject` (the record it is about), `details`
# and `refused`.
class VirtualClinic::Audit
  def self.log(account:, action:, **attributes)
    subject = attributes.delete(:subject)
    VirtualClinicAuditLog.create!(account: account, action: action, subject_type: subject&.class&.name, subject_id: subject&.id,
                                  **attributes.slice(:user, :agent_key, :details, :refused))
  end
end
