# The person's own job in the clinic ("Recepção"), shown next to their name
# in the Auris Agents Equipe list. Administrators change anyone's in Agents.
class Api::V2::Accounts::VirtualClinic::ProfilesController < Api::V1::Accounts::BaseController
  include RequiresCapability
  requires_capability 'module.virtual_clinic'

  def update
    authorize :virtual_clinic, :show?
    account_user = Current.account_user
    if account_user.update(title: params[:title].to_s.strip.presence)
      render json: { title: account_user.title }
    else
      render json: { message: account_user.errors.full_messages.join(' ') }, status: :unprocessable_entity
    end
  end
end
