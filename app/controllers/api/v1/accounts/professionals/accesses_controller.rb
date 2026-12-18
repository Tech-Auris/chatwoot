# The professional's Acesso tab: POST invites the professional by e-mail to sign in to their own
# agenda (role `professional`), PATCH sets whether they read every patient's medical record (else only
# the patients they saw), DELETE removes the login and keeps the record. Administrators only, on the
# Padrão plan (ProfessionalPolicy#access?).
class Api::V1::Accounts::Professionals::AccessesController < Api::V1::Accounts::BaseController
  before_action :fetch_professional

  def create
    Professionals::LoginService.new(professional: @professional, inviter: Current.user).grant!(params.require(:email).to_s.strip.downcase)
    render_professional
  rescue Professionals::LoginService::Error => e
    render json: { message: e.message }, status: :unprocessable_entity
  end

  # PATCH { sees_all_medical_records }: whether the professional reads every patient's medical record
  # or only the ones they saw (the default).
  def update
    @professional.update!(sees_all_medical_records: ActiveModel::Type::Boolean.new.cast(params.require(:sees_all_medical_records)))
    render_professional
  end

  def destroy
    Professionals::LoginService.new(professional: @professional).revoke!
    render_professional
  end

  private

  def fetch_professional
    @professional = Current.account.professionals.find(params[:professional_id])
    authorize(@professional, :access?)
  end

  def render_professional
    @professional.reload
    render 'api/v1/accounts/professionals/show'
  end
end
