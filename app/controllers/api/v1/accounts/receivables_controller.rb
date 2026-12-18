# Financeiro › Contas a receber (Padrão plan): the installments of the clinic's invoices, by due
# month, unit, payer and status, with the month's cards; the manual invoice ("+ Nova cobrança");
# registering and refunding payments; cancelling an invoice. Administrators, managers and agents
# (the front desk) operate it; professionals don't reach it (ProfessionalAccess).
class Api::V1::Accounts::ReceivablesController < Api::V1::Accounts::BaseController
  include RequiresCapability

  LIST_INCLUDES = [:patient, :clinic_insurer, :clinic_unit, :source, :items, :installments].freeze

  requires_capability 'module.financial'
  before_action :ensure_padrao_plan
  rescue_from ClinicInvoice::InvalidOperation, with: :render_unprocessable

  # GET ?month=YYYY-MM&clinic_unit_id&payer_kind&status&patient_id (patient_id lists every month).
  def index
    installments = scoped_installments
    rows = filter_status(installments).includes(:payments, clinic_invoice: LIST_INCLUDES).order(:due_on, :id)
    render json: { summary: summary(installments.active), payload: rows.map { |installment| installment_json(installment) } }
  end

  def create
    invoice = ::Receivables::CreateManualService.new(account: Current.account, params: manual_params, user: Current.user).perform
    render json: { payload: invoice_json(invoice) }
  end

  def show_invoice
    render json: { payload: invoice_json(invoice) }
  end

  def cancel_invoice
    invoice.cancel!(reason: params[:reason], user: Current.user)
    render json: { payload: invoice_json(invoice) }
  end

  def register_payment
    installment = installments_of_account.find(params[:installment_id])
    ::Receivables::RegisterPaymentService.new(installment: installment, params: payment_params, user: Current.user).perform
    render json: { payload: invoice_json(installment.clinic_invoice.reload) }
  end

  def cancel_payment
    payment = ClinicPayment.where(account_id: Current.account.id).find(params[:payment_id])
    ::Receivables::CancelPaymentService.new(payment: payment, reason: params[:reason], user: Current.user).perform
    render json: { payload: invoice_json(payment.clinic_installment.clinic_invoice.reload) }
  end

  private

  def ensure_padrao_plan
    render json: { error: I18n.t('errors.patients.padrao_only') }, status: :forbidden unless Current.account.erp_enabled?
  end

  def invoice
    @invoice ||= Current.account.clinic_invoices.find(params[:invoice_id])
  end

  def installments_of_account
    ClinicInstallment.joins(:clinic_invoice).where(clinic_invoices: { account_id: Current.account.id })
  end

  def scoped_installments
    installments = installments_of_account
    installments = installments.where(clinic_invoices: { patient_id: params[:patient_id] }) if params[:patient_id].present?
    installments = installments.where(due_on: month_range) if params[:patient_id].blank?
    installments = installments.where(clinic_invoices: { clinic_unit_id: params[:clinic_unit_id] }) if params[:clinic_unit_id].present?
    installments = installments.where(clinic_invoices: { payer_kind: params[:payer_kind] }) if params[:payer_kind].present?
    installments
  end

  def month_range
    month = params[:month].present? ? Date.strptime(params[:month], '%Y-%m') : Date.current
    month.all_month
  end

  # Canceled installments only show when asked for; "overdue" is computed from the due date.
  def filter_status(installments)
    case params[:status]
    when 'overdue' then installments.overdue
    when 'canceled', 'open', 'partially_paid', 'paid'
      installments.where(status: params[:status]).then { |scope| params[:status] == 'open' ? scope.where(due_on: Date.current..) : scope }
    else installments.active
    end
  end

  # The cards add up to the list: to receive = received + open (not yet due) + overdue.
  def summary(installments)
    rows = installments.pluck(:amount_cents, :paid_cents, :due_on, :status)
    today = Date.current
    overdue, open = rows.reject { |row| row[3] == 'paid' }.partition { |row| row[2] < today }
    remaining = ->(list) { list.sum { |amount, paid| [amount - paid, 0].max } }
    { to_receive_cents: rows.sum(&:first), received_cents: rows.sum(&:second), open_cents: remaining.call(open),
      overdue_cents: remaining.call(overdue) }
  end

  def manual_params
    params.permit(:clinic_unit_id, :payer_kind, :patient_id, :clinic_insurer_id, :description, :total_cents, :installments_count,
                  :first_due_on)
  end

  def payment_params
    params.permit(:amount_cents, :payment_method, :card_brand, :paid_on, :notes)
  end

  def render_unprocessable(error)
    render json: { error: error.message }, status: :unprocessable_entity
  end

  def installment_json(installment)
    installment.slice(:id, :number, :due_on, :amount_cents, :paid_cents).merge(
      status: installment.display_status, remaining_cents: installment.remaining_cents,
      installments_count: installment.clinic_invoice.installments.size,
      invoice: invoice_summary_json(installment.clinic_invoice),
      payments: installment.payments.map { |payment| payment_json(payment) }
    )
  end

  def invoice_summary_json(invoice)
    invoice.slice(:id, :payer_kind, :patient_id, :clinic_insurer_id, :clinic_unit_id, :competence_month, :description, :total_cents,
                  :status, :cancel_reason, :source_type, :source_id).merge(
                    payer_name: invoice.payer_name, clinic_unit_name: invoice.clinic_unit.name, source_label: source_label(invoice),
                    items_count: invoice.items.size
                  )
  end

  def invoice_json(invoice)
    invoice_summary_json(invoice).merge(
      items: invoice.items.map { |item| item.slice(:id, :description, :amount_cents, :appointment_procedure_id) },
      installments: invoice.installments.includes(:payments).map do |installment|
        installment.slice(:id, :number, :due_on, :amount_cents, :paid_cents).merge(
          status: installment.display_status, remaining_cents: installment.remaining_cents,
          payments: installment.payments.map { |payment| payment_json(payment) }
        )
      end
    )
  end

  def payment_json(payment)
    payment.slice(:id, :amount_cents, :payment_method, :card_brand, :paid_on, :notes, :cancel_reason).merge(
      canceled: payment.canceled?, received_by_name: payment.received_by&.name
    )
  end

  def source_label(invoice)
    case invoice.source
    when Quote then invoice.source.display_number
    when Appointment then invoice.source.scheduled_for&.in_time_zone&.strftime('%d/%m/%Y %H:%M')
    end
  end
end
