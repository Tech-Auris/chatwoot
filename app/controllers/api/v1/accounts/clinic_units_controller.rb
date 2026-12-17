# The clinic's units (ClinicUnit) with their differentials and business hours, saved together from
# the unit screen. A unit is never deleted, only deactivated (`active: false`).
class Api::V1::Accounts::ClinicUnitsController < Api::V1::Accounts::BaseController
  before_action :fetch_unit, only: %i[show update]
  before_action -> { authorize(@unit || ClinicUnit) }

  def index
    @units = Current.account.clinic_units.includes(:business_hours).order(:name)
  end

  def show; end

  def create
    @unit = Current.account.clinic_units.new
    save_unit
    render :show
  end

  def update
    save_unit
    render :show
  end

  private

  def fetch_unit
    @unit = Current.account.clinic_units.find(params[:id])
  end

  def save_unit
    ActiveRecord::Base.transaction do
      @unit.update!(unit_params)
      @unit.replace_differentials!(differential_params) if params.key?(:differentials)
      @unit.save_business_hours!(business_hour_params) if params.key?(:business_hours)
    end
    @unit.reload
  end

  def unit_params
    params.permit(
      :name, :integration_code, :email, :zip_code, :street, :number, :complement, :neighborhood, :city, :state, :maps_url, :instagram_url,
      :website_url, :telemedicine, :not_performed_state, :arrival_advance_minutes, :min_booking_notice_minutes,
      :late_tolerance_minutes, :rescheduling_policy_state, :cancellation_policy_state, :no_show_policy_state, :insurance_acceptance, :active,
      references: [], other_scope_items: [], not_performed: [], required_booking_fields: [], custom_booking_fields: [],
      critical_rules: [], specific_rules: [], rescheduling_rules: [], cancellation_rules: [], no_show_rules: [], patient_guidance: [],
      phones: %i[sector number responsible], infrastructure: ClinicUnit::INFRASTRUCTURE_ITEMS, other_facilities: %i[name description]
    )
  end

  def differential_params
    params.permit(differentials: %i[category text]).fetch(:differentials, [])
  end

  def business_hour_params
    params.permit(business_hours: %i[weekday active opens_at closes_at note]).fetch(:business_hours, [])
  end
end
