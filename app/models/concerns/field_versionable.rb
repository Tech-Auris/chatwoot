# Keeps the previous values of some fields as FieldVersion rows, in the same
# transaction as the save, so Super Admin can show and restore them:
#
#   include FieldVersionable
#   field_versionable :ai_prompt_system_message
#
# A field is read with its reader method; a model whose fields are not columns
# (Account, with keys of `settings`) overrides `field_value_before_last_save`.
module FieldVersionable
  extend ActiveSupport::Concern

  included do
    class_attribute :versioned_fields, instance_writer: false, default: []
    has_many :field_versions, as: :versionable, dependent: :delete_all
    after_update :record_field_versions
  end

  class_methods do
    def field_versionable(*fields)
      self.versioned_fields = fields.map(&:to_s)
    end
  end

  def field_value_before_last_save(field)
    attribute_before_last_save(field)
  end

  def field_versions_account_id
    account_id
  end

  private

  def record_field_versions
    versioned_fields.each do |field|
      before = field_value_before_last_save(field)
      next if before.nil? || before == public_send(field)

      FieldVersion.record!(self, field, before)
    end
  end
end
