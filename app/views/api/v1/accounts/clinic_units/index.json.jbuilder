json.payload @units do |unit|
  json.extract! unit, :id, :name, :city, :active, :integration_code, :integration_name
  json.completeness ClinicUnits::Completeness.new(unit).as_json
end
