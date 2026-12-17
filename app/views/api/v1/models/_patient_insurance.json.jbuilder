json.extract! resource, :id, :patient_id, :insurer_id, :insurance_plan_id, :card_number, :card_valid_until, :holder_name, :primary
json.insurer_name resource.insurer.name
json.insurance_plan_name resource.insurance_plan&.name
json.expired resource.expired?
