json.extract! resource, :id, :name, :ans_code, :integration_code, :integration_name, :notes, :plans_scope, :active
json.plans resource.plans, :id, :name, :code, :kind, :integration_code, :integration_name, :notes, :excluded, :exclusion_reason, :active
