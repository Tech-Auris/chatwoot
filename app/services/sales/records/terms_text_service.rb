# The full terms text of the version an acceptance points to, apart from the
# rest because it runs up to 500 thousand characters. The hash is recomputed
# so the reader knows the stored text is the one accepted.
class Sales::Records::TermsTextService
  def initialize(acceptance)
    @acceptance = acceptance
  end

  def perform
    version = @acceptance.terms_version
    {
      acceptance_id: @acceptance.id,
      terms_version: Sales::Records::LegalService.serialize_version(version),
      hash_matches: self.class.hash_matches?(version),
      content: version.content
    }
  end

  def self.hash_matches?(version)
    Digest::SHA256.hexdigest(version.content.to_s) == version.content_hash
  end
end
