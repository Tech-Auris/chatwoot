# OpenAI embeddings for the clinic search (text-embedding-3-small, 1536 dimensions), with the
# installation's OpenAI key (Super Admin › Configurações › Captain › CAPTAIN_OPEN_AI_API_KEY, the key
# the story asks for). OSS only: production runs without enterprise/, so no Captain EmbeddingService.
class Clinic::Embedding
  MODEL = LlmConstants::DEFAULT_EMBEDDING_MODEL

  def self.api_key
    InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_API_KEY')&.value.presence
  end

  def self.api_base
    InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_ENDPOINT')&.value.presence&.chomp('/')
  end

  # One vector per text, in order.
  def self.vectors(texts)
    Llm::Config.with_api_key(api_key, api_base: api_base) do |context|
      context.embed(Array(texts), model: MODEL).vectors
    end
  end

  # The query's vector, or nil without a key or when OpenAI fails: the search then runs lexical + trigram only.
  def self.query_vector(text)
    return if api_key.blank?

    vectors([text]).first
  rescue RubyLLM::Error, Faraday::Error => e
    Rails.logger.warn("[Clinic::Embedding] query embedding failed: #{e.message}")
    nil
  end
end
