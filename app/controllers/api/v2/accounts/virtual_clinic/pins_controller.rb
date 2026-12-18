# The charts a person pinned to their panel (T14, Padrão). Pinning keeps the
# queries, never the numbers; `data` runs them again (VirtualClinic::PinRefresher).
class Api::V2::Accounts::VirtualClinic::PinsController < Api::V1::Accounts::BaseController
  include RequiresCapability
  include VirtualClinicPlanGate
  requires_capability 'module.virtual_clinic'

  before_action { authorize :virtual_clinic, :show? }
  before_action { require_plan!('pin_chart') }
  before_action :set_pin, only: %i[destroy data]

  def index
    render json: { pins: pins.order(:created_at).map(&:as_json) }
  end

  def create
    message = VirtualClinicMessage.joins(:thread).find_by!(id: params.require(:message_id),
                                                           virtual_clinic_threads: { account_id: Current.account.id, user_id: Current.user.id })
    attributes = ::VirtualClinic::PinBuilder.new(message, params[:chart_index]).attributes
    raise ActiveRecord::RecordNotFound, 'Chart not found' if attributes.nil?

    render json: pins.create!(attributes).as_json
  end

  def destroy
    @pin.destroy!
    head :ok
  end

  def data
    render json: ::VirtualClinic::PinRefresher.new(@pin, Current.user).perform
  end

  private

  def pins
    Current.account.virtual_clinic_pins.where(user: Current.user)
  end

  def set_pin
    @pin = pins.find(params[:id])
  end
end
