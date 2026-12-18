# Embeds clinic search entries in one OpenAI call. Idempotent: an entry whose text was already
# embedded (embedded_digest = content_digest) is skipped, so a retry or a second enqueue costs nothing.
# Without an installation OpenAI key it does nothing; the lexical and trigram searches still find the entry.
class Clinic::EmbedSearchEntryJob < ApplicationJob
  queue_as :low

  BATCH_SIZE = 100

  retry_on RubyLLM::RateLimitError, RubyLLM::ServerError, RubyLLM::ServiceUnavailableError, Faraday::Error,
           wait: :polynomially_longer, attempts: 5
  discard_on RubyLLM::UnauthorizedError, RubyLLM::PaymentRequiredError, RubyLLM::ForbiddenError

  def perform(entry_ids)
    return if Clinic::Embedding.api_key.blank?

    entries = ClinicSearchEntry.where(id: entry_ids).pending_embedding.to_a
    return if entries.empty?

    vectors = Clinic::Embedding.vectors(entries.map(&:texto))
    entries.zip(vectors).each do |entry, vector|
      entry.update!(embedding: vector, embedded_digest: entry.content_digest, embedded_at: Time.current)
    end
  end
end
