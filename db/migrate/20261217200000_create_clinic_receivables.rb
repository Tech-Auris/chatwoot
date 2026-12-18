class CreateClinicReceivables < ActiveRecord::Migration[7.1]
  def change # rubocop:disable Metrics/AbcSize, Metrics/MethodLength
    add_column :clinic_insurers, :payment_term_days, :integer

    create_table :clinic_invoices do |t|
      t.references :account, null: false, index: true
      t.references :clinic_unit, null: false, index: true
      t.integer :payer_kind, null: false, default: 0
      t.references :patient, index: true
      t.references :clinic_insurer, index: false
      t.references :source, polymorphic: true, index: true
      t.date :competence_month
      t.string :description
      t.integer :total_cents, null: false, default: 0
      t.integer :status, null: false, default: 0
      t.references :created_by, index: false
      t.datetime :canceled_at
      t.references :canceled_by, index: false
      t.text :cancel_reason
      t.timestamps
    end
    # One open monthly invoice per insurer: each attended appointment adds an item to it.
    add_index :clinic_invoices, [:clinic_insurer_id, :competence_month], unique: true, where: 'status <> 3',
                                                                         name: 'index_clinic_invoices_on_insurer_month'

    create_table :clinic_invoice_items do |t|
      t.references :clinic_invoice, null: false, index: true
      t.references :appointment_procedure, index: true
      t.string :description, null: false
      t.integer :amount_cents, null: false, default: 0
      t.timestamps
    end

    create_table :clinic_installments do |t|
      t.references :clinic_invoice, null: false, index: true
      t.integer :number, null: false, default: 1
      t.date :due_on, null: false, index: true
      t.integer :amount_cents, null: false, default: 0
      t.integer :paid_cents, null: false, default: 0
      t.integer :status, null: false, default: 0
      t.timestamps
    end

    create_table :clinic_payments do |t|
      t.references :account, null: false, index: true
      t.references :clinic_installment, null: false, index: true
      t.integer :amount_cents, null: false
      t.string :payment_method, null: false
      t.string :card_brand
      t.date :paid_on, null: false
      t.references :received_by, index: false
      t.text :notes
      t.datetime :canceled_at
      t.references :canceled_by, index: false
      t.text :cancel_reason
      t.timestamps
    end
  end
end
