# Approves a clinic proposal, by the patient on the public page (`patient_link`) or by the team
# ("Marcar aprovada", `staff`). The patient can only approve an open proposal within its validity.
# The event keeps the installments of the chosen condition, monthly from the approval date: the
# receivables of the Financeiro module are generated from them.
class Quotes::ApproveService
  def initialize(quote:, via:, user: nil)
    @quote = quote
    @via = via.to_s
    @user = user
  end

  def perform
    raise Quote::InvalidTransition, I18n.t('errors.quotes.not_approvable') if @via == 'patient_link' && !@quote.approvable_by_patient?

    now = Time.current
    @quote.transition!(:approved, actor: @user || @quote.patient, metadata: { via: @via, installments: installments(now.to_date) },
                                  approved_at: now, approved_via: @via, approved_by: @user)
    @quote
  end

  private

  def installments(start)
    @quote.calculation.installments.each_with_index.map do |amount_cents, index|
      { number: index + 1, due_on: (start + index.months).iso8601, amount_cents: amount_cents }
    end
  end
end
