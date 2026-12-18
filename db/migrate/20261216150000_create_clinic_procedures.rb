class CreateClinicProcedures < ActiveRecord::Migration[7.1]
  KINDS = {
    'consultations' => 'Consultas', 'lab_tests' => 'Exames Laboratoriais', 'imaging' => 'Exames de Imagem',
    'functional_tests' => 'Exames Funcionais', 'surgery' => 'Procedimentos Cirúrgicos', 'aesthetics' => 'Procedimentos Estéticos',
    'dentistry' => 'Odontologia', 'physiotherapy' => 'Fisioterapia & Reabilitação', 'vaccines' => 'Vacinas & Imunização',
    'infusion' => 'Infusão & Aplicação', 'medical_procedure' => 'Procedimento Médico', 'mental_health' => 'Saúde Mental & Psicoterapia',
    'complementary' => 'Terapias Complementares', 'nutrition' => 'Nutrição & Suplementação', 'custom' => 'Personalizada'
  }.freeze

  def up # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    create_table :procedure_category_kinds do |t|
      t.string :key, null: false, index: { unique: true }
      t.string :name, null: false
      t.boolean :active, default: true, null: false
      t.timestamps
    end

    create_table :clinic_procedure_categories do |t|
      t.references :clinic_unit, null: false, foreign_key: { on_delete: :cascade }
      t.references :procedure_category_kind, null: false, foreign_key: true
      t.string :name
      t.text :description
      t.boolean :requires_specific_professional, default: false, null: false
      t.boolean :active, default: true, null: false
      t.string :legacy_id
      t.timestamps
    end

    create_table :clinic_procedures do |t|
      t.references :clinic_unit, null: false, foreign_key: { on_delete: :cascade }
      t.references :clinic_procedure_category, foreign_key: true
      t.string :name, null: false
      t.string :integration_code
      t.string :tuss_code
      t.integer :duration_minutes
      t.string :price_state, default: 'unset', null: false
      t.integer :base_price_cents
      t.string :price_note
      t.text :description
      t.text :notes
      t.text :patient_guidance
      t.boolean :requires_specific_professional, default: false, null: false
      t.boolean :ai_bookable, default: true, null: false
      t.boolean :active, default: true, null: false
      t.string :legacy_id
      t.timestamps
    end

    now = Time.current
    rows = KINDS.map { |key, name| { key: key, name: name, active: true, created_at: now, updated_at: now } }
    execute(<<~SQL.squish)
      INSERT INTO procedure_category_kinds (key, name, active, created_at, updated_at) VALUES
      #{rows.map { |row| "(#{connection.quote(row[:key])}, #{connection.quote(row[:name])}, true, #{connection.quote(now)}, #{connection.quote(now)})" }.join(', ')}
    SQL
  end

  def down
    drop_table :clinic_procedures
    drop_table :clinic_procedure_categories
    drop_table :procedure_category_kinds
  end
end
