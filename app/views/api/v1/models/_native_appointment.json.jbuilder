zone = Time.find_zone(resource.clinic_unit&.timezone || resource.account.local_time_zone)
json.id resource.id
json.status resource.status
json.starts_at resource.scheduled_for&.in_time_zone(zone)&.iso8601
# Ready for the AI: date (dd/mm/yyyy), weekday (seg…dom) and time (HH:MM) in the unit's zone.
json.merge!(Agenda::LocalTime.fields(resource.scheduled_for.in_time_zone(zone))) if resource.scheduled_for
json.ends_at resource.finishes_at&.in_time_zone(zone)&.iso8601
json.arrived_at resource.arrived_at&.in_time_zone(zone)&.iso8601
json.attended_at resource.attended_at&.in_time_zone(zone)&.iso8601
json.extract! resource, :walk_in, :return_visit, :notes, :created_via, :cancel_reason, :erp_source_id, :external_id
json.mirrored resource.mirrored?
json.editable !resource.mirrored?
# display_id: the one funnel/move and conversations/:id/appointments take.
json.conversation_id resource.conversation&.display_id
json.contact do
  json.id resource.contact_id
  json.name resource.contact.name
  json.patient_id resource.contact.patient&.id
end
json.professional do
  json.id resource.professional_id
  json.name resource.professional_name
end
json.clinic_unit do
  json.id resource.clinic_unit_id
  json.name resource.clinic_unit&.name
end
json.expected_amount resource.expected_amount_cents && (resource.expected_amount_cents / 100.0)
json.procedures resource.procedures do |procedure|
  json.extract! procedure, :clinic_procedure_id, :payer_kind, :clinic_insurer_id, :clinic_insurance_plan_id, :clinic_private_payment_method_id
  json.name procedure.procedure_name
  json.amount procedure.amount_cents && (procedure.amount_cents / 100.0)
end
