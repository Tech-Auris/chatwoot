# "Webhook de entrada": the ERP, n8n or any system POSTs to a flow's URL to
# start it for a contact. Body: { "contact": { "phone_number" | "email" |
# "identifier", "name" }, "data": { … } }; `data` is available to the blocks as
# {{trigger.data.<key>}}. A contact not found is created (it needs a phone or
# an e-mail). The token in the URL is the credential.
class Webhooks::FlowsController < ActionController::API
  def create
    flow = Flow.live.find_by(webhook_token: params[:token])
    return head :not_found if flow.nil? || flow.published_version&.trigger&.dig('type') != 'webhook'

    contact = find_or_create_contact(flow.account)
    return render json: { error: 'contact phone_number, email or identifier is required' }, status: :unprocessable_entity if contact.nil?

    result = Flows::StartService.new(flow: flow, contact: contact, started_by: :trigger, payload: { 'data' => data_param }).perform
    return render json: { error: result.reason }, status: :unprocessable_entity unless result.started?

    render json: { execution_id: result.execution.id }, status: :accepted
  end

  private

  def contact_params
    params.fetch(:contact, {}).permit(:phone_number, :email, :identifier, :name)
  end

  def data_param
    data = params[:data]
    data.respond_to?(:to_unsafe_h) ? data.to_unsafe_h : {}
  end

  def find_or_create_contact(account) # rubocop:disable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity
    attributes = contact_params
    contacts = account.contacts
    contact = contacts.find_by(identifier: attributes[:identifier]) if attributes[:identifier].present?
    contact ||= contacts.from_email(attributes[:email]) if attributes[:email].present?
    contact ||= contacts.find_by(phone_number: normalized_phone(attributes[:phone_number])) if attributes[:phone_number].present?
    return contact if contact
    return if attributes[:email].blank? && attributes[:phone_number].blank?

    contacts.create!(name: attributes[:name].presence || attributes[:email] || attributes[:phone_number], email: attributes[:email].presence,
                     phone_number: normalized_phone(attributes[:phone_number]), identifier: attributes[:identifier].presence)
  end # rubocop:enable Metrics/AbcSize,Metrics/CyclomaticComplexity,Metrics/PerceivedComplexity

  def normalized_phone(phone)
    return if phone.blank?

    digits = phone.to_s.gsub(/\D/, '')
    "+#{digits}"
  end
end
