# The screens of the professional login (Minha agenda, Meus pacientes): only a member with the
# `professional` role and a linked Professional reaches them; anyone else gets 403.
module ProfessionalOnly
  extend ActiveSupport::Concern

  included do
    before_action :ensure_linked_professional
  end

  private

  def ensure_linked_professional
    return if current_professional.present?

    render json: { error: I18n.t('errors.professional.forbidden') }, status: :forbidden
  end
end
