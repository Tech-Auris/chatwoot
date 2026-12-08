class CreateTrackedLinks < ActiveRecord::Migration[7.1]
  def change
    create_tracked_links
    create_tracked_link_clicks
  end

  private

  def create_tracked_links
    create_table :tracked_links do |t|
      t.references :account, null: false, index: false
      t.references :inbox, null: false, index: true
      t.references :created_by, index: false
      t.string :name, null: false
      t.string :origem, null: false
      t.string :campaign_name
      t.text :message_text, null: false
      t.string :slug, null: false, index: { unique: true }
      t.string :code, null: false
      t.boolean :active, null: false, default: true
      t.timestamps
    end
    add_index :tracked_links, [:account_id, :code], unique: true
  end

  def create_tracked_link_clicks
    create_table :tracked_link_clicks do |t|
      t.references :tracked_link, null: false, index: true
      t.references :account, null: false, index: false
      t.references :inbox, null: false, index: false
      t.references :conversation, index: false
      t.jsonb :params, null: false, default: {}
      t.string :user_agent
      t.string :ip_hash
      t.datetime :created_at, null: false
    end
    add_index :tracked_link_clicks, [:inbox_id, :created_at]
  end
end
