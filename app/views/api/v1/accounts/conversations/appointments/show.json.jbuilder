json.payload @appointments do |appointment|
  json.id appointment.id
  # display_id: the one PATCH conversations/:id/appointments takes.
  json.conversation_id appointment.conversation.display_id
  json.source_id appointment.erp_source_id
  json.source_name appointment.erp_source&.name
  json.external_id appointment.external_id
  json.status appointment.status
  json.scheduled_for appointment.scheduled_for&.iso8601
  json.attended_at appointment.attended_at&.iso8601
  json.expected_amount appointment.expected_amount_cents && (appointment.expected_amount_cents / 100.0)
  json.realized_amount appointment.realized_amount_cents && (appointment.realized_amount_cents / 100.0)
  json.realized_amount_manual appointment.realized_amount_manual
  json.professional do
    json.id appointment.professional_external_id
    json.name appointment.professional_name
  end
  json.procedure do
    json.id appointment.procedure_external_id
    json.name appointment.procedure_name
  end
  json.procedures appointment.procedures do |procedure|
    json.id procedure.procedure_external_id
    json.name procedure.procedure_name
    json.amount_paid procedure.amount_paid_cents && (procedure.amount_paid_cents / 100.0)
  end
end
