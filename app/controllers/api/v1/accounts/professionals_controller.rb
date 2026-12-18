# The clinic's professionals with, per unit, their weekly schedule and the insurers they take,
# saved together from the professional's page. `?clinic_unit_id=` lists one unit's professionals;
# the response also brings the account's specialties for the autocomplete. Never deleted, only
# deactivated.
class Api::V1::Accounts::ProfessionalsController < Api::V1::Accounts::BaseController
  before_action :fetch_professional, only: %i[show update]
  before_action -> { authorize(@professional || Professional) }

  def index
    professionals = Current.account.professionals.includes(:user, :specialties, professional_units: %i[schedules insurer_rules]).order(:name)
    professionals = professionals.active if params[:active] == 'true'
    if params[:clinic_unit_id].present?
      professionals = professionals.joins(:professional_units).where(professional_units: { clinic_unit_id: params[:clinic_unit_id] })
    end
    @professionals = professionals
    @specialties = Current.account.specialties.order(:name).pluck(:name)
  end

  def show; end

  def create
    @professional = Current.account.professionals.new
    save_professional
    render :show
  end

  def update
    save_professional
    render :show
  end

  private

  def fetch_professional
    @professional = Current.account.professionals.find(params[:id])
  end

  def save_professional
    ActiveRecord::Base.transaction do
      @professional.assign_attributes(professional_params)
      @professional.specialty_names = params[:specialties] if params.key?(:specialties)
      @professional.save!
      save_units if params.key?(:units)
    end
    @professional.reload
  end

  # Each unit sent keeps its link (and prices); a unit left out is removed with its schedule and prices.
  def save_units
    units = params.permit(units: [:clinic_unit_id, :insurers_scope, { schedules: %i[weekday starts_at ends_at note] },
                                  { insurers: %i[clinic_insurer_id excluded exclusion_reason] }]).fetch(:units, [])
    @professional.professional_units.where.not(clinic_unit_id: units.pluck(:clinic_unit_id)).destroy_all
    units.each do |unit|
      link = @professional.professional_units.find_or_initialize_by(clinic_unit: Current.account.clinic_units.find(unit[:clinic_unit_id]))
      link.update!(insurers_scope: unit[:insurers_scope] || link.insurers_scope)
      link.replace_schedules!(unit[:schedules]) if unit.key?(:schedules)
      link.replace_insurer_rules!(unit[:insurers]) if unit.key?(:insurers)
    end
  end

  def professional_params
    params.permit(
      :prefix, :name, :integration_code, :council, :council_number, :council_uf, :rqe, :age_scope, :min_age, :max_age, :age_note,
      :when_to_seek, :instagram_url, :private_payment_note, :absence_reason, :absence_note, :color, :active,
      education: [], differentials: [], experiences: [], symptoms: [], conditions: []
    )
  end
end
