# The clinic's hybrid search index (lexical + trigram + vector), one readable `texto` per entry that
# both ranks and reaches the AI. Built from the base layer by Clinic::SearchIndexer.
class CreateClinicSearchEntries < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/MethodLength
    create_table :clinic_search_entries do |t|
      t.references :account, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.string :entity_type, null: false
      t.bigint :entity_id, null: false
      t.references :clinic_unit, foreign_key: { on_delete: :cascade }
      t.string :titulo, null: false
      t.text :texto, null: false
      t.jsonb :refs, default: {}, null: false
      t.virtual :fts, type: :tsvector, stored: true,
                      as: "to_tsvector('portuguese'::regconfig, f_unaccent((titulo)::text || ' ' || texto))"
      t.vector :embedding, limit: 1536
      t.string :content_digest, null: false
      t.string :embedded_digest
      t.datetime :embedded_at
      t.timestamps
    end

    add_index :clinic_search_entries, %i[account_id entity_type]
    add_index :clinic_search_entries, %i[account_id entity_type entity_id clinic_unit_id], unique: true, nulls_not_distinct: true,
                                                                                           name: 'index_clinic_search_entries_unique'
    add_index :clinic_search_entries, :fts, using: :gin
    add_index :clinic_search_entries, 'f_unaccent((titulo)::text) gin_trgm_ops', using: :gin, name: 'index_clinic_search_entries_titulo_trgm'
    add_index :clinic_search_entries, 'f_unaccent(texto) gin_trgm_ops', using: :gin, name: 'index_clinic_search_entries_texto_trgm'
    add_index :clinic_search_entries, :embedding, using: :hnsw, opclass: :vector_cosine_ops
  end
end
