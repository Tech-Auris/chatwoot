# The clinic's guided setup ("Cadastro guiado", a full-screen wizard over the clinic overview).
# `show` prefills it: the clinic's contact data (on the account), the plan limits, the active units
# with their business hours and the counts the later blocks summarize. `update` saves the Clínica
# block; the units are saved through ClinicUnitsController. `complete` stamps the end of the setup
# once. Only for accounts migrated off the Dashboard; any other account gets a 404.
class Api::V1::Accounts::ClinicSetupsController < Api::V1::Accounts::BaseController
  before_action :ensure_migrated
  before_action -> { authorize(:clinic_setup) }

  def show
    @units = Current.account.clinic_units.active.includes(:business_hours, :differentials).order(:created_at, :id)
    @counts = setup_counts
  end

  def update
    Current.account.update!(clinic_params)
    head :no_content
  end

  def complete
    unless Current.account.clinic_onboarding_completed_at
      Current.account.update!(clinic_onboarding_completed_at: Time.current, clinic_onboarding_completed_by_id: Current.user.id)
    end
    head :no_content
  end

  private

  def ensure_migrated
    raise ActiveRecord::RecordNotFound unless Current.account.internal_onboarding_migrated?
  end

  def clinic_params
    attrs = params.permit(:name, :email, :responsible, :whatsapp)
    { name: attrs[:name], email_contact: attrs[:email], name_owner: attrs[:responsible], phone_contact: attrs[:whatsapp].to_s.gsub(/\D/, '') }
  end

  def setup_counts
    units = Current.account.clinic_units.active
    unit_ids = units.select(:id)
    {
      insurers: ClinicInsurer.active.where(clinic_unit_id: unit_ids).distinct.count(:name),
      price_tables: ClinicPriceTable.active.where(clinic_unit_id: unit_ids).distinct.count(:name),
      procedures: ClinicProcedure.active.where(clinic_unit_id: unit_ids).count,
      professionals: Current.account.professionals.active.count,
      private_only: units.exists? && units.where.not(insurance_acceptance: 'none').none?
    }
  end
end
