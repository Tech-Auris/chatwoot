json.extract! resource, :id, :name, :ans_code, :integration_code, :notes, :plans_scope, :active
json.plans resource.plans, :id, :name, :code, :kind, :integration_code, :notes, :excluded, :exclusion_reason, :active
