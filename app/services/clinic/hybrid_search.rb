# Searches the account's clinic index (ClinicSearchEntry) with three rankings fused by weighted
# Reciprocal Rank Fusion, in one SQL:
#   - lexical: tsvector (portuguese + unaccent) against an OR of the query's terms, so extra words in
#     the question do not drop a match (plainto_tsquery demanded every word);
#   - trigram: word similarity on the title and the text, for typos ("dermatolgia", "Sousa");
#   - semantic: cosine distance to the query's OpenAI embedding, for concepts ("dor na pele").
# Weights default to the Dashboard's 0.35 / 0.30 / 0.35, overridable with CLINIC_SEARCH_WEIGHTS
# ("lexical,trigram,semantic"). Without a query embedding (no key, OpenAI down, entry not embedded
# yet) the lexical and trigram rankings still answer.
class Clinic::HybridSearch
  DEFAULT_WEIGHTS = [0.35, 0.30, 0.35].freeze
  RRF_K = 60
  CANDIDATES = 50
  TRIGRAM_THRESHOLD = 0.3
  DEFAULT_MATCH_COUNT = 8
  MAX_MATCH_COUNT = 30

  SQL = <<~SQL.squish.freeze
    WITH scoped AS (
      SELECT id, titulo, texto, fts, embedding FROM clinic_search_entries
      WHERE account_id = :account_id %<filters>s
    ),
    terms AS (
      SELECT NULLIF(replace(plainto_tsquery('portuguese', f_unaccent(:query))::text, '&', '|'), '')::tsquery AS q,
             f_unaccent(lower(:query)) AS normalized
    ),
    lexical AS (
      SELECT scoped.id, ROW_NUMBER() OVER (ORDER BY ts_rank_cd(scoped.fts, terms.q) DESC, scoped.id) AS rank
      FROM scoped, terms WHERE scoped.fts @@ terms.q ORDER BY rank LIMIT :candidates
    ),
    trigram AS (
      SELECT id, ROW_NUMBER() OVER (ORDER BY similarity DESC, id) AS rank FROM (
        SELECT scoped.id, GREATEST(word_similarity(f_unaccent(lower(scoped.titulo)), terms.normalized),
                                   word_similarity(terms.normalized, f_unaccent(lower(scoped.texto)))) AS similarity
        FROM scoped, terms
      ) similarities WHERE similarity >= :threshold ORDER BY rank LIMIT :candidates
    ),
    semantic AS (
      SELECT id, ROW_NUMBER() OVER (ORDER BY embedding <=> CAST(:vector AS vector), id) AS rank
      FROM scoped WHERE embedding IS NOT NULL AND :vector IS NOT NULL ORDER BY rank LIMIT :candidates
    )
    SELECT entries.entity_type, entries.titulo, entries.texto, entries.refs,
           COALESCE(:lexical / (:k + lexical.rank), 0) + COALESCE(:trigram / (:k + trigram.rank), 0)
             + COALESCE(:semantic / (:k + semantic.rank), 0) AS score
    FROM clinic_search_entries entries
    LEFT JOIN lexical ON lexical.id = entries.id
    LEFT JOIN trigram ON trigram.id = entries.id
    LEFT JOIN semantic ON semantic.id = entries.id
    WHERE lexical.id IS NOT NULL OR trigram.id IS NOT NULL OR semantic.id IS NOT NULL
    ORDER BY score DESC, entries.id LIMIT :match_count
  SQL

  attr_reader :account, :query, :entity_types, :unit, :match_count

  def initialize(account:, query:, entity_types: nil, unit: nil, match_count: nil)
    @account = account
    @query = query.to_s.strip
    @entity_types = Array(entity_types).compact_blank & ClinicSearchEntry::ENTITY_TYPES
    @unit = unit
    @match_count = (match_count.presence || DEFAULT_MATCH_COUNT).to_i.clamp(1, MAX_MATCH_COUNT)
  end

  def self.weights
    values = ENV.fetch('CLINIC_SEARCH_WEIGHTS', '').split(',').map(&:to_f)
    values.size == 3 ? values : DEFAULT_WEIGHTS
  end

  def perform
    return [] if query.blank?

    ClinicSearchEntry.find_by_sql([sql, binds]).map do |entry|
      { entity_type: entry.entity_type, titulo: entry.titulo, texto: entry.texto, refs: entry.refs, score: entry.score.to_f.round(6) }
    end
  end

  private

  def binds
    lexical, trigram, semantic = self.class.weights
    { account_id: account.id, query: query, entity_types: entity_types, unit_id: unit_id, vector: vector, candidates: CANDIDATES,
      threshold: TRIGRAM_THRESHOLD, k: RRF_K, lexical: lexical, trigram: trigram, semantic: semantic, match_count: match_count }
  end

  def vector
    @vector ||= Clinic::Embedding.query_vector(query)&.then { |values| "[#{values.join(',')}]" }
  end

  # A unit id, or a unit name (accents and case ignored). An unknown unit does not filter.
  def unit_id
    return if unit.blank?
    return @unit_id if defined?(@unit_id)

    units = account.clinic_units
    @unit_id = if unit.to_s.match?(/\A\d+\z/)
                 units.find_by(id: unit)&.id
               else
                 units.find_by('f_unaccent(lower(name)) = f_unaccent(lower(?))', unit.to_s.strip)&.id
               end
  end

  def sql
    filters = [('AND entity_type IN (:entity_types)' if entity_types.any?),
               ('AND (clinic_unit_id = :unit_id OR clinic_unit_id IS NULL)' if unit_id)].compact.join(' ')
    format(SQL, filters: filters)
  end
end
