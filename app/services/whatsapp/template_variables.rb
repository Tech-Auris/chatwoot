# The text variables a WhatsApp template declares ({{nome}} or {{1}} in its
# body and in a text header). Meta refuses (#132000) a send that leaves any
# of them out, so a blank one has to stop the send before it reaches Meta.
module Whatsapp::TemplateVariables
  PLACEHOLDER = /\{\{\s*(\w+)\s*\}\}/
  SECTIONS = %w[body header].freeze

  # { 'body' => ['nome'], 'header' => ['1'] }
  def self.declared(template)
    Array(template&.dig('components')).each_with_object({}) do |component, variables|
      section = component['type'].to_s.downcase
      next unless SECTIONS.include?(section)

      keys = component['text'].to_s.scan(PLACEHOLDER).flatten.uniq
      variables[section] = keys if keys.any?
    end
  end

  # Declared variables whose value is missing, empty or only spaces.
  def self.blank(template, processed_params)
    declared(template).flat_map do |section, keys|
      values = processed_params.is_a?(Hash) ? processed_params[section] : nil
      keys.select { |key| !values.is_a?(Hash) || values[key].blank? }
    end
  end
end
