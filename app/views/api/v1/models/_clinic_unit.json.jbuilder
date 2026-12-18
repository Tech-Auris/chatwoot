json.extract! resource, :id, :name, :integration_code, :integration_name, :email, :zip_code, :street, :number, :complement, :neighborhood, :city, :state, :maps_url,
              :references, :instagram_url, :website_url, :phones, :telemedicine, :other_scope_items, :not_performed,
              :not_performed_state, :infrastructure, :other_facilities, :arrival_advance_minutes, :min_booking_notice_minutes,
              :late_tolerance_minutes, :required_booking_fields, :custom_booking_fields, :critical_rules, :specific_rules,
              :rescheduling_rules, :rescheduling_policy_state, :cancellation_rules, :cancellation_policy_state, :no_show_rules,
              :no_show_policy_state, :patient_guidance, :insurance_acceptance, :timezone, :active
json.scope_categories resource.scope_categories
json.differentials resource.differentials, :id, :category, :text
json.business_hours resource.business_hours do |hour|
  json.weekday hour.weekday
  json.active hour.active
  json.opens_at hour.opens_at&.strftime('%H:%M')
  json.closes_at hour.closes_at&.strftime('%H:%M')
  json.note hour.note
end
json.completeness ClinicUnits::Completeness.new(resource).as_json
