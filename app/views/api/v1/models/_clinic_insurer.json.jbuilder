json.extract! resource, :id, :name, :ans_code, :integration_code, :integration_name, :notes, :plans_scope, :procedures_scope, :active,
              :card_min_digits, :card_max_digits, :card_validity_required, :payment_term_days
json.plans resource.plans, :id, :name, :code, :kind, :integration_code, :integration_name, :notes, :excluded, :exclusion_reason, :active
json.procedure_exclusions resource.procedure_exclusions do |exclusion|
  json.extract! exclusion, :id, :clinic_procedure_id, :notes
  json.procedure_name exclusion.clinic_procedure.name
end
