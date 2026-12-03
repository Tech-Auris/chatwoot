json.meta do
  json.total @total
  json.page @current_page
  json.per_page Api::V1::Accounts::AppointmentsController::PER_PAGE
end

json.payload @appointments do |appointment|
  json.id appointment.id
  # display_id: the id funnel/move and conversations/:id/appointments take.
  json.conversation_id appointment.conversation.display_id
  json.erp_source_id appointment.erp_source_id
  json.external_id appointment.external_id
  json.status appointment.status
  json.scheduled_for appointment.scheduled_for&.iso8601
  json.procedure_external_id appointment.procedure_external_id
  json.procedure_name appointment.procedure_name
  json.funnel_stage_name appointment.conversation.funnel_stage&.name
end
