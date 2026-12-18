# A clinic record linked to an item of the clinic's ERP: `integration_code` is
# the item's code (what the AI books with), `integration_name` its name when it
# was linked, read from the ERP and never from the browser.
#
# With an ERP connected, a code saved by a user must be an item of the record's
# category in that ERP (see ErpCatalog::Source); the Auris team (SuperAdmin)
# may save any code, the way out for an ERP that can't list its items. Without
# a user (Dashboard import, rake) or without an ERP, the code is saved as is.
# Unlinking (a blank code) always works. Several records may share one code.
module ErpLinkable
  extend ActiveSupport::Concern

  included do
    validate :erp_link_item, if: :will_save_change_to_integration_code?
  end

  class_methods do
    # `account` and `scope` (the insurer's code, for plans) take the record.
    def erp_link(category, account:, scope: nil)
      define_method(:erp_link_category) { category }
      define_method(:erp_link_account) { account.call(self) }
      define_method(:erp_link_scope) { scope&.call(self) }
    end
  end

  private

  def erp_link_item
    self.integration_code = integration_code.to_s.strip.presence
    self.integration_name = nil
    return unless erp_link_checked?

    source = ErpCatalog::Source.for(erp_link_account)
    listable = source&.categories&.include?(erp_link_category)
    return self.integration_name = erp_link_name(source) if Current.user.is_a?(SuperAdmin)
    return errors.add(:base, I18n.t('erp_catalog.errors.not_listable')) unless listable

    erp_link_from_erp(source)
  end

  # A code saved by a user, with the account's ERP connected.
  def erp_link_checked?
    integration_code.present? && Current.user.present? && ErpCatalog::Source.integration_for(erp_link_account).present?
  end

  def erp_link_from_erp(source)
    self.integration_name = source.find(erp_link_category, integration_code, scope: erp_link_scope)&.dig(:name)
    errors.add(:base, I18n.t('erp_catalog.errors.item_not_found', code: integration_code)) if integration_name.nil?
  rescue ErpCatalog::Source::Error => e
    errors.add(:base, I18n.t('erp_catalog.errors.unavailable', error: e.message))
  end

  # The Auris team saves any code: the name when the ERP knows it.
  def erp_link_name(source)
    return unless source&.categories&.include?(erp_link_category)

    source.find(erp_link_category, integration_code, scope: erp_link_scope)&.dig(:name)
  rescue ErpCatalog::Source::Error
    nil
  end
end
