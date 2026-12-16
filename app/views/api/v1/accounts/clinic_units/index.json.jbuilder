json.payload @units do |unit|
  json.extract! unit, :id, :name, :city, :active
  json.completeness ClinicUnits::Completeness.new(unit).as_json
end
