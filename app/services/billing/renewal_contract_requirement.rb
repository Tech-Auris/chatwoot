# Whether the customer signs the contract again before paying a renewal:
#
#   * a customer with no contract signed through the hiring area (hired
#     before it) signs the contract in force on Autentique;
#   * a customer who signed signs again only when a later version of the
#     template was published as "exige nova assinatura na renovação";
#   * everyone else just ticks "li e concordo", with links to the contract and
#     the terms of use.
#
# Either way the terms of use are accepted again on the page (a
# TermsAcceptance of the version in force).
class Billing::RenewalContractRequirement
  pattr_initialize :renewal

  def signature_required?
    return @signature_required if defined?(@signature_required)

    last = last_signed_contract
    @signature_required = last.nil? ||
                          SalesContractTemplate.where('version > ?', last.template_version).exists?(requires_resign_on_renewal: true)
  end

  def satisfied?
    renewal.terms_accepted_at.present? && (!signature_required? || renewal.sales_contract&.status_signed? == true)
  end

  # The contract the customer signed last, outside this renewal.
  def last_signed_contract
    account = renewal.account
    signed = SalesContract.status_signed
    signed.where(account_id: account.id).or(signed.where(sales_quote_id: SalesQuote.where(account_id: account.id).select(:id)))
          .where('license_renewal_id IS NULL OR license_renewal_id <> ?', renewal.id)
          .includes(:sales_contract_template).order(signed_at: :desc).first
  end
end
