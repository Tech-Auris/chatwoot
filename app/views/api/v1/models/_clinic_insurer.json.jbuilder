json.extract! resource, :id, :name, :ans_code, :integration_code, :notes, :plans_scope, :active, :card_min_digits, :card_max_digits,
              :card_validity_required, :payment_term_days
json.plans resource.plans, :id, :name, :code, :kind, :integration_code, :notes, :excluded, :exclusion_reason, :active
