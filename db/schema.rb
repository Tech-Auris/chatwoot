# This file is auto-generated from the current state of the database. Instead
# of editing this file, please use the migrations feature of Active Record to
# incrementally modify your database, and then regenerate this schema definition.
#
# This file is the source Rails uses to define your schema when running `bin/rails
# db:schema:load`. When creating a new database, `bin/rails db:schema:load` tends to
# be faster and is potentially less error prone than running all of your
# migrations from scratch. Old migrations may fail to apply correctly if those
# migrations use external dependencies or application code.
#
# It's strongly recommended that you check this file into your version control system.

ActiveRecord::Schema[7.1].define(version: 2026_12_19_000000) do
  # These extensions should be enabled to support this database
  enable_extension "btree_gist"
  enable_extension "pg_stat_statements"
  enable_extension "pg_trgm"
  enable_extension "pgcrypto"
  enable_extension "plpgsql"
  enable_extension "unaccent"
  enable_extension "vector"

  # Custom SQL functions (required before index creation)
  execute <<~SQL
    CREATE OR REPLACE FUNCTION f_unaccent(text)
      RETURNS text LANGUAGE sql IMMUTABLE PARALLEL SAFE STRICT
      AS $func$ SELECT public.unaccent('public.unaccent', $1) $func$
  SQL

  create_table "access_profiles", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.integer "base_role", default: 0, null: false
    t.jsonb "permissions", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "default", default: false, null: false
    t.index "account_id, lower((name)::text)", name: "index_access_profiles_on_account_id_and_lower_name", unique: true
    t.index ["account_id", "base_role"], name: "index_access_profiles_on_account_id_and_base_role_default", unique: true, where: "\"default\""
    t.index ["account_id"], name: "index_access_profiles_on_account_id"
  end

  create_table "access_tokens", force: :cascade do |t|
    t.string "owner_type"
    t.bigint "owner_id"
    t.string "token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["owner_type", "owner_id"], name: "index_access_tokens_on_owner_type_and_owner_id"
    t.index ["token"], name: "index_access_tokens_on_token", unique: true
  end

  create_table "account_ai_profiles", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "assistant_name"
    t.string "assistant_role"
    t.text "objective"
    t.text "scope"
    t.text "restrictions", default: [], null: false, array: true
    t.text "writing_style"
    t.text "human_escalation"
    t.string "languages", default: ["pt-BR"], null: false, array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_ai_profiles_on_account_id", unique: true
  end

  create_table "account_ai_tools", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "ai_tool_id", null: false
    t.boolean "enabled", default: true, null: false
    t.text "prompt_override"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "ai_tool_id"], name: "index_account_ai_tools_on_account_id_and_ai_tool_id", unique: true
    t.index ["ai_tool_id"], name: "index_account_ai_tools_on_ai_tool_id"
  end

  create_table "account_auris_configs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "auris_config_id", null: false
    t.text "value"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "auris_config_id"], name: "index_account_auris_configs_on_account_id_and_auris_config_id", unique: true
    t.index ["auris_config_id"], name: "index_account_auris_configs_on_auris_config_id"
  end

  create_table "account_billing_events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sales_quote_id"
    t.string "event", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "created_at"], name: "index_account_billing_events_on_account_id_and_created_at"
  end

  create_table "account_health_scores", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "score", null: false
    t.jsonb "breakdown", default: {}, null: false
    t.date "captured_on", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "captured_on"], name: "index_account_health_scores_on_account_id_and_captured_on", unique: true
    t.index ["account_id"], name: "index_account_health_scores_on_account_id"
    t.index ["captured_on"], name: "index_account_health_scores_on_captured_on"
  end

  create_table "account_integrations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "erp_source_id", null: false
    t.jsonb "config", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "erp_source_id"], name: "index_account_integrations_on_account_id_and_erp_source_id", unique: true
    t.index ["erp_source_id"], name: "index_account_integrations_on_erp_source_id"
  end

  create_table "account_prompts", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "ai_prompt_system_message", null: false
    t.bigint "inbox_ids", default: [], null: false, array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_prompts_on_account_id"
    t.index ["account_id"], name: "index_account_prompts_one_general_per_account", unique: true, where: "(inbox_ids = '{}'::bigint[])"
    t.index ["inbox_ids"], name: "index_account_prompts_on_inbox_ids", using: :gin
  end

  create_table "account_saml_settings", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "sso_url"
    t.text "certificate"
    t.string "sp_entity_id"
    t.string "idp_entity_id"
    t.json "role_mappings", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_saml_settings_on_account_id"
  end

  create_table "account_secretaries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "secretary_version_id"
    t.bigint "simulator_version_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "ai_model_id"
    t.index ["account_id"], name: "index_account_secretaries_on_account_id", unique: true
    t.index ["ai_model_id"], name: "index_account_secretaries_on_ai_model_id"
    t.index ["secretary_version_id"], name: "index_account_secretaries_on_secretary_version_id"
    t.index ["simulator_version_id"], name: "index_account_secretaries_on_simulator_version_id"
  end

  create_table "account_statuses", force: :cascade do |t|
    t.integer "status", null: false
    t.string "label", null: false
    t.string "name", null: false
    t.boolean "send_private_message", default: false, null: false
    t.text "private_message"
    t.integer "message_cooldown_minutes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["status"], name: "index_account_statuses_on_status", unique: true
  end

  create_table "account_subscription_items", force: :cascade do |t|
    t.bigint "account_subscription_id", null: false
    t.string "stripe_product_id"
    t.string "stripe_price_id"
    t.string "name", null: false
    t.string "kind", default: "plan", null: false
    t.integer "quantity", default: 1, null: false
    t.integer "unit_amount", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_subscription_id"], name: "index_account_subscription_items_on_account_subscription_id"
  end

  create_table "account_subscriptions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sales_quote_id"
    t.string "billing_cycle", null: false
    t.string "payment_method", null: false
    t.date "cycle_started_on", null: false
    t.string "stripe_subscription_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_account_subscriptions_on_account_id", unique: true
    t.index ["sales_quote_id"], name: "index_account_subscriptions_on_sales_quote_id"
  end

  create_table "account_users", force: :cascade do |t|
    t.bigint "account_id"
    t.bigint "user_id"
    t.integer "role", default: 0
    t.bigint "inviter_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "active_at", precision: nil
    t.integer "availability", default: 0, null: false
    t.boolean "auto_offline", default: true, null: false
    t.bigint "custom_role_id"
    t.bigint "agent_capacity_policy_id"
    t.bigint "access_profile_id"
    t.string "title", limit: 40
    t.index ["access_profile_id"], name: "index_account_users_on_access_profile_id"
    t.index ["account_id", "user_id"], name: "uniq_user_id_per_account_id", unique: true
    t.index ["account_id"], name: "index_account_users_on_account_id"
    t.index ["agent_capacity_policy_id"], name: "index_account_users_on_agent_capacity_policy_id"
    t.index ["custom_role_id"], name: "index_account_users_on_custom_role_id"
    t.index ["user_id"], name: "index_account_users_on_user_id"
  end

  create_table "accounts", id: :serial, force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.integer "locale", default: 16
    t.string "domain", limit: 100
    t.string "support_email", limit: 100
    t.bigint "feature_flags", default: 0, null: false
    t.integer "auto_resolve_duration"
    t.jsonb "limits", default: {}
    t.jsonb "custom_attributes", default: {}
    t.integer "status", default: 0
    t.jsonb "internal_attributes", default: {}, null: false
    t.jsonb "settings", default: {}
    t.decimal "average_ticket", precision: 12, scale: 2
    t.boolean "funnel_enabled", default: false, null: false
    t.boolean "ai_status_uses_attribute", default: true, null: false
    t.boolean "multi_language_ai", default: false, null: false
    t.boolean "inbox_view_menu_enabled", default: false, null: false
    t.boolean "help_center_menu_enabled", default: false, null: false
    t.integer "environment", default: 0, null: false
    t.bigint "simulator_inbox_id"
    t.boolean "campaigns_live_chat_menu_enabled", default: false, null: false
    t.boolean "campaigns_sms_menu_enabled", default: false, null: false
    t.boolean "settings_macros_menu_enabled", default: false, null: false
    t.string "stripe_customer_id"
    t.boolean "token_billing_enabled", default: true, null: false
    t.boolean "whatsapp_groups_enabled", default: true, null: false
    t.bigint "erp_source_id"
    t.boolean "mcp_enabled", default: false, null: false
    t.datetime "mcp_enabled_at"
    t.bigint "mcp_enabled_by_id"
    t.boolean "virtual_clinic_enabled", default: false, null: false
    t.boolean "management_menu_enabled", default: false, null: false
    t.string "name_owner"
    t.string "phone_contact"
    t.string "email_contact"
    t.bigint "feature_flags_ext_1", default: 0, null: false
    t.boolean "reopen_hands_to_ai", default: false, null: false
    t.string "guid"
    t.datetime "billing_overdue_since"
    t.string "billing_invoice_url"
    t.integer "status_before_billing"
    t.integer "billing_hold_status"
    t.datetime "billing_suspended_at"
    t.string "billing_contact_name"
    t.string "billing_contact_phone"
    t.string "billing_contact_email"
    t.integer "token_payment_method", default: 0, null: false
    t.string "token_payment_method_id"
    t.datetime "token_payment_missing_since"
    t.string "billing_ai_hold_reasons", default: [], null: false, array: true
    t.boolean "internal_onboarding_migrated", default: false, null: false
    t.boolean "erp_enabled", default: false, null: false
    t.datetime "clinic_onboarding_completed_at"
    t.bigint "clinic_onboarding_completed_by_id"
    t.string "billing_ladder_track"
    t.index ["billing_overdue_since"], name: "index_accounts_on_billing_overdue_since", where: "(billing_overdue_since IS NOT NULL)"
    t.index ["erp_source_id"], name: "index_accounts_on_erp_source_id"
    t.index ["guid"], name: "index_accounts_on_guid", unique: true
    t.index ["status"], name: "index_accounts_on_status"
    t.index ["stripe_customer_id"], name: "index_accounts_on_stripe_customer_id", unique: true, where: "(stripe_customer_id IS NOT NULL)"
  end

  create_table "action_mailbox_inbound_emails", force: :cascade do |t|
    t.integer "status", default: 0, null: false
    t.string "message_id", null: false
    t.string "message_checksum", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["message_id", "message_checksum"], name: "index_action_mailbox_inbound_emails_uniqueness", unique: true
  end

  create_table "active_storage_attachments", force: :cascade do |t|
    t.string "name", null: false
    t.string "record_type", null: false
    t.bigint "record_id", null: false
    t.bigint "blob_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.index ["blob_id"], name: "index_active_storage_attachments_on_blob_id"
    t.index ["record_type", "record_id", "name", "blob_id"], name: "index_active_storage_attachments_uniqueness", unique: true
  end

  create_table "active_storage_blobs", force: :cascade do |t|
    t.string "key", null: false
    t.string "filename", null: false
    t.string "content_type"
    t.text "metadata"
    t.bigint "byte_size", null: false
    t.string "checksum"
    t.datetime "created_at", precision: nil, null: false
    t.string "service_name", null: false
    t.index ["key"], name: "index_active_storage_blobs_on_key", unique: true
  end

  create_table "active_storage_variant_records", force: :cascade do |t|
    t.bigint "blob_id", null: false
    t.string "variation_digest", null: false
    t.index ["blob_id", "variation_digest"], name: "index_active_storage_variant_records_uniqueness", unique: true
  end

  create_table "activity_logs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "auditable_type", null: false
    t.bigint "auditable_id"
    t.string "auditable_label"
    t.string "action", null: false
    t.jsonb "audited_changes", default: {}, null: false
    t.string "actor_type", null: false
    t.bigint "actor_id"
    t.string "actor_label"
    t.string "source", null: false
    t.string "ip_address"
    t.string "request_id"
    t.datetime "created_at", null: false
    t.index ["account_id", "created_at"], name: "index_activity_logs_on_account_id_and_created_at"
    t.index ["actor_type", "actor_id"], name: "index_activity_logs_on_actor_type_and_actor_id"
    t.index ["auditable_type", "auditable_id"], name: "index_activity_logs_on_auditable_type_and_auditable_id"
  end

  create_table "agent_bot_inboxes", force: :cascade do |t|
    t.integer "inbox_id"
    t.integer "agent_bot_id"
    t.integer "status", default: 0
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "account_id"
  end

  create_table "agent_bots", force: :cascade do |t|
    t.string "name"
    t.string "description"
    t.string "outgoing_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "account_id"
    t.integer "bot_type", default: 0
    t.jsonb "bot_config", default: {}
    t.string "secret"
    t.index ["account_id"], name: "index_agent_bots_on_account_id"
  end

  create_table "agent_capacity_policies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 255, null: false
    t.text "description"
    t.jsonb "exclusion_rules", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_agent_capacity_policies_on_account_id"
  end

  create_table "ai_assignment_attempts", force: :cascade do |t|
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.bigint "team_id", null: false
    t.bigint "agent_assigned_id"
    t.bigint "triggered_by_id", null: false
    t.bigint "online_user_ids", default: [], null: false, array: true
    t.datetime "created_at", null: false
    t.integer "reason", default: 0, null: false
    t.bigint "eligible_user_ids", array: true
    t.index ["account_id", "created_at"], name: "index_ai_assignment_attempts_on_account_id_and_created_at"
    t.index ["agent_assigned_id"], name: "index_ai_assignment_attempts_on_agent_assigned_id"
    t.index ["conversation_id"], name: "index_ai_assignment_attempts_on_conversation_id"
    t.index ["online_user_ids"], name: "index_ai_assignment_attempts_on_online_user_ids", using: :gin
    t.index ["team_id"], name: "index_ai_assignment_attempts_on_team_id"
  end

  create_table "ai_models", force: :cascade do |t|
    t.bigint "ai_provider_id", null: false
    t.string "name", null: false
    t.string "key", null: false
    t.string "model_id", null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ai_provider_id"], name: "index_ai_models_on_ai_provider_id"
    t.index ["key"], name: "index_ai_models_on_key", unique: true
  end

  create_table "ai_providers", force: :cascade do |t|
    t.string "name", null: false
    t.string "key", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_ai_providers_on_key", unique: true
  end

  create_table "ai_tools", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.text "default_prompt"
    t.text "absence_phrase"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_ai_tools_on_key", unique: true
  end

  create_table "applied_slas", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sla_policy_id", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "sla_status", default: 0
    t.index ["account_id", "sla_policy_id", "conversation_id"], name: "index_applied_slas_on_account_sla_policy_conversation", unique: true
    t.index ["account_id"], name: "index_applied_slas_on_account_id"
    t.index ["conversation_id"], name: "index_applied_slas_on_conversation_id"
    t.index ["sla_policy_id"], name: "index_applied_slas_on_sla_policy_id"
  end

  create_table "appointment_procedures", force: :cascade do |t|
    t.bigint "appointment_id", null: false
    t.bigint "account_id", null: false
    t.string "procedure_external_id"
    t.string "procedure_name"
    t.integer "amount_paid_cents"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "clinic_procedure_id"
    t.string "payer_kind"
    t.bigint "clinic_insurer_id"
    t.bigint "clinic_insurance_plan_id"
    t.bigint "clinic_private_payment_method_id"
    t.integer "amount_cents"
    t.index ["account_id"], name: "index_appointment_procedures_on_account_id"
    t.index ["appointment_id"], name: "index_appointment_procedures_on_appointment_id"
    t.index ["clinic_insurance_plan_id"], name: "index_appointment_procedures_on_clinic_insurance_plan_id"
    t.index ["clinic_insurer_id"], name: "index_appointment_procedures_on_clinic_insurer_id"
    t.index ["clinic_private_payment_method_id"], name: "idx_on_clinic_private_payment_method_id_2a44b56a92"
    t.index ["clinic_procedure_id"], name: "index_appointment_procedures_on_clinic_procedure_id"
  end

  create_table "appointments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id"
    t.bigint "contact_id", null: false
    t.bigint "erp_source_id"
    t.string "external_id"
    t.datetime "scheduled_for"
    t.string "professional_external_id"
    t.string "professional_name"
    t.string "procedure_external_id"
    t.string "procedure_name"
    t.integer "status", default: 0, null: false
    t.datetime "attended_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "expected_amount_cents"
    t.integer "realized_amount_cents"
    t.boolean "realized_amount_manual", default: false, null: false
    t.bigint "professional_id"
    t.bigint "clinic_unit_id"
    t.datetime "ends_at"
    t.datetime "arrived_at"
    t.boolean "walk_in", default: false, null: false
    t.boolean "return_visit", default: false, null: false
    t.text "notes"
    t.integer "created_via"
    t.string "cancel_reason"
    t.index ["account_id", "erp_source_id", "external_id"], name: "index_appointments_on_account_source_external", unique: true
    t.index ["account_id", "scheduled_for"], name: "index_appointments_on_account_id_and_scheduled_for"
    t.index ["clinic_unit_id"], name: "index_appointments_on_clinic_unit_id"
    t.index ["contact_id"], name: "index_appointments_on_contact_id"
    t.index ["conversation_id"], name: "index_appointments_on_conversation_id"
    t.index ["erp_source_id"], name: "index_appointments_on_erp_source_id"
    t.index ["professional_id", "scheduled_for"], name: "index_appointments_on_professional_id_and_scheduled_for"
    t.exclusion_constraint "professional_id WITH =, tsrange(scheduled_for, ends_at) WITH &&", where: "(status = ANY (ARRAY[0, 1, 2])) AND (walk_in = false) AND (erp_source_id IS NULL) AND (professional_id IS NOT NULL) AND (scheduled_for IS NOT NULL) AND (ends_at IS NOT NULL)", using: :gist, name: "appointments_no_professional_overlap"
  end

  create_table "article_embeddings", force: :cascade do |t|
    t.bigint "article_id", null: false
    t.text "term", null: false
    t.vector "embedding", limit: 1536
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["embedding"], name: "index_article_embeddings_on_embedding", using: :ivfflat
  end

  create_table "articles", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "portal_id", null: false
    t.integer "category_id"
    t.integer "folder_id"
    t.string "title"
    t.text "description"
    t.text "content"
    t.integer "status"
    t.integer "views"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "author_id"
    t.bigint "associated_article_id"
    t.jsonb "meta", default: {}
    t.string "slug", null: false
    t.integer "position"
    t.string "locale", default: "en", null: false
    t.index ["account_id"], name: "index_articles_on_account_id"
    t.index ["associated_article_id"], name: "index_articles_on_associated_article_id"
    t.index ["author_id"], name: "index_articles_on_author_id"
    t.index ["portal_id"], name: "index_articles_on_portal_id"
    t.index ["slug"], name: "index_articles_on_slug", unique: true
    t.index ["status"], name: "index_articles_on_status"
    t.index ["views"], name: "index_articles_on_views"
  end

  create_table "assignment_policies", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", limit: 255, null: false
    t.text "description"
    t.integer "assignment_order", default: 0, null: false
    t.integer "conversation_priority", default: 0, null: false
    t.integer "fair_distribution_limit", default: 100, null: false
    t.integer "fair_distribution_window", default: 3600, null: false
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "name"], name: "index_assignment_policies_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_assignment_policies_on_account_id"
    t.index ["enabled"], name: "index_assignment_policies_on_enabled"
  end

  create_table "attachments", id: :serial, force: :cascade do |t|
    t.integer "file_type", default: 0
    t.string "external_url"
    t.float "coordinates_lat", default: 0.0
    t.float "coordinates_long", default: 0.0
    t.integer "message_id", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "fallback_title"
    t.string "extension"
    t.jsonb "meta", default: {}
    t.index ["account_id"], name: "index_attachments_on_account_id"
    t.index ["message_id"], name: "index_attachments_on_message_id"
  end

  create_table "audience_contacts", force: :cascade do |t|
    t.bigint "audience_id", null: false
    t.bigint "contact_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["audience_id", "contact_id"], name: "index_audience_contacts_on_audience_id_and_contact_id", unique: true
    t.index ["contact_id"], name: "index_audience_contacts_on_contact_id"
  end

  create_table "audience_events", force: :cascade do |t|
    t.bigint "audience_id", null: false
    t.integer "kind", null: false
    t.bigint "user_id"
    t.bigint "campaign_id"
    t.integer "contacts_count", default: 0, null: false
    t.string "format"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["audience_id"], name: "index_audience_events_on_audience_id"
  end

  create_table "audiences", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "kind", default: 0, null: false
    t.string "source", default: "manual", null: false
    t.jsonb "rule", default: [], null: false
    t.jsonb "exclusion", default: [], null: false
    t.jsonb "window", default: {"type" => "all"}, null: false
    t.integer "contacts_count", default: 0, null: false
    t.datetime "counted_at"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_audiences_on_account_id"
  end

  create_table "audits", force: :cascade do |t|
    t.bigint "auditable_id"
    t.string "auditable_type"
    t.bigint "associated_id"
    t.string "associated_type"
    t.bigint "user_id"
    t.string "user_type"
    t.string "username"
    t.string "action"
    t.jsonb "audited_changes"
    t.integer "version", default: 0
    t.string "comment"
    t.string "remote_address"
    t.string "request_uuid"
    t.datetime "created_at", precision: nil
    t.index ["associated_type", "associated_id"], name: "associated_index"
    t.index ["auditable_type", "auditable_id", "version"], name: "auditable_index"
    t.index ["created_at"], name: "index_audits_on_created_at"
    t.index ["request_uuid"], name: "index_audits_on_request_uuid"
    t.index ["user_id", "user_type"], name: "user_index"
  end

  create_table "auris_configs", force: :cascade do |t|
    t.string "config_key", null: false
    t.string "value_type", null: false
    t.text "default_value"
    t.text "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["config_key"], name: "index_auris_configs_on_config_key", unique: true
  end

  create_table "automation_rule_pending_executions", force: :cascade do |t|
    t.bigint "automation_rule_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.bigint "message_id"
    t.datetime "due_at", null: false
    t.string "episode_key", null: false
    t.integer "status", default: 0, null: false
    t.string "skip_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "activity_seen_at"
    t.index ["account_id"], name: "index_automation_rule_pending_executions_on_account_id"
    t.index ["automation_rule_id", "conversation_id", "episode_key"], name: "uniq_automation_pending_execution_episode", unique: true
    t.index ["automation_rule_id"], name: "index_automation_rule_pending_executions_on_automation_rule_id"
    t.index ["conversation_id"], name: "index_automation_rule_pending_executions_on_conversation_id"
    t.index ["status", "due_at"], name: "index_automation_rule_pending_executions_on_status_and_due_at"
    t.index ["status", "updated_at"], name: "index_automation_pending_executions_on_status_and_updated_at"
  end

  create_table "automation_rules", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.string "event_name", null: false
    t.jsonb "conditions", default: "{}", null: false
    t.jsonb "actions", default: "{}", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "active", default: true, null: false
    t.integer "execution_delay"
    t.string "execution_delay_trigger"
    t.bigint "flow_id"
    t.jsonb "flow_backup"
    t.index ["account_id"], name: "index_automation_rules_on_account_id"
    t.index ["flow_id"], name: "index_automation_rules_on_flow_id"
  end

  create_table "calls", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "message_id"
    t.bigint "accepted_by_agent_id"
    t.string "provider_call_id", null: false
    t.integer "provider", default: 0, null: false
    t.integer "direction", null: false
    t.string "status", default: "ringing", null: false
    t.datetime "started_at"
    t.integer "duration_seconds"
    t.string "end_reason"
    t.jsonb "meta", default: {}
    t.text "transcript"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "contact_id"], name: "index_calls_on_account_id_and_contact_id"
    t.index ["account_id", "conversation_id"], name: "index_calls_on_account_id_and_conversation_id"
    t.index ["message_id"], name: "index_calls_on_message_id"
    t.index ["provider", "provider_call_id"], name: "index_calls_on_provider_and_provider_call_id", unique: true
  end

  create_table "campaign_spends", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "provider", null: false
    t.string "source_id", null: false
    t.string "source_type", null: false
    t.date "period_start", null: false
    t.date "period_end", null: false
    t.integer "amount_cents", default: 0, null: false
    t.string "currency", null: false
    t.datetime "last_synced_at", null: false
    t.jsonb "external_metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "period_start", "period_end"], name: "idx_on_account_id_period_start_period_end_7b6f75a74c"
    t.index ["account_id", "provider", "source_id", "source_type", "period_start", "period_end"], name: "index_campaign_spends_unique", unique: true
  end

  create_table "campaigns", force: :cascade do |t|
    t.integer "display_id", null: false
    t.string "title", null: false
    t.text "description"
    t.text "message", null: false
    t.integer "sender_id"
    t.boolean "enabled", default: true
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.jsonb "trigger_rules", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "campaign_type", default: 0, null: false
    t.integer "campaign_status", default: 0, null: false
    t.jsonb "audience", default: []
    t.datetime "scheduled_at", precision: nil
    t.boolean "trigger_only_during_business_hours", default: false
    t.jsonb "template_params", default: {}, null: false
    t.integer "cadence_seconds", default: 10, null: false
    t.string "conversation_label"
    t.string "audience_file_name"
    t.integer "skipped_opt_out_count", default: 0, null: false
    t.bigint "audience_source_id"
    t.jsonb "recurrence_rule"
    t.integer "recurrence_status"
    t.datetime "next_run_at"
    t.integer "resend_after_days", default: 30, null: false
    t.bigint "parent_campaign_id"
    t.string "skipped_reason"
    t.integer "skipped_recent_count", default: 0, null: false
    t.integer "skipped_blank_variable_count", default: 0, null: false
    t.index ["account_id"], name: "index_campaigns_on_account_id"
    t.index ["audience_source_id"], name: "index_campaigns_on_audience_source_id"
    t.index ["campaign_status"], name: "index_campaigns_on_campaign_status"
    t.index ["campaign_type"], name: "index_campaigns_on_campaign_type"
    t.index ["inbox_id"], name: "index_campaigns_on_inbox_id"
    t.index ["next_run_at"], name: "index_campaigns_on_next_run_at"
    t.index ["parent_campaign_id"], name: "index_campaigns_on_parent_campaign_id"
    t.index ["scheduled_at"], name: "index_campaigns_on_scheduled_at"
  end

  create_table "canned_responses", id: :serial, force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "short_code"
    t.text "content"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "inbox_id"
    t.index ["inbox_id"], name: "index_canned_responses_on_inbox_id"
  end

  create_table "captain_assistant_responses", force: :cascade do |t|
    t.string "question", null: false
    t.text "answer", null: false
    t.vector "embedding", limit: 1536
    t.bigint "assistant_id", null: false
    t.bigint "documentable_id"
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "status", default: 1, null: false
    t.string "documentable_type"
    t.boolean "edited", default: false, null: false
    t.index ["account_id"], name: "index_captain_assistant_responses_on_account_id"
    t.index ["assistant_id"], name: "index_captain_assistant_responses_on_assistant_id"
    t.index ["documentable_id", "documentable_type"], name: "idx_cap_asst_resp_on_documentable"
    t.index ["embedding"], name: "vector_idx_knowledge_entries_embedding", using: :ivfflat
    t.index ["status"], name: "index_captain_assistant_responses_on_status"
  end

  create_table "captain_assistants", force: :cascade do |t|
    t.string "name", null: false
    t.bigint "account_id", null: false
    t.string "description"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "config", default: {}, null: false
    t.jsonb "response_guidelines", default: []
    t.jsonb "guardrails", default: []
    t.index ["account_id"], name: "index_captain_assistants_on_account_id"
  end

  create_table "captain_custom_tools", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "slug", null: false
    t.string "title", null: false
    t.text "description"
    t.string "http_method", default: "GET", null: false
    t.text "endpoint_url", null: false
    t.text "request_template"
    t.text "response_template"
    t.string "auth_type", default: "none"
    t.jsonb "auth_config", default: {}
    t.jsonb "param_schema", default: []
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "slug"], name: "index_captain_custom_tools_on_account_id_and_slug", unique: true
    t.index ["account_id"], name: "index_captain_custom_tools_on_account_id"
  end

  create_table "captain_documents", force: :cascade do |t|
    t.string "name"
    t.text "external_link", null: false
    t.text "content"
    t.bigint "assistant_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "status", default: 0, null: false
    t.jsonb "metadata", default: {}
    t.integer "sync_status"
    t.datetime "last_synced_at"
    t.datetime "last_sync_attempted_at"
    t.index "assistant_id, md5(external_link)", name: "idx_captain_documents_on_assistant_id_and_external_link_md5", unique: true
    t.index ["account_id", "assistant_id", "sync_status", "last_synced_at"], name: "idx_captain_documents_on_account_assistant_sync_stats"
    t.index ["account_id", "sync_status"], name: "index_captain_documents_on_account_id_and_sync_status"
    t.index ["account_id"], name: "index_captain_documents_on_account_id"
    t.index ["assistant_id"], name: "index_captain_documents_on_assistant_id"
    t.index ["status"], name: "index_captain_documents_on_status"
  end

  create_table "captain_inboxes", force: :cascade do |t|
    t.bigint "captain_assistant_id", null: false
    t.bigint "inbox_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["captain_assistant_id", "inbox_id"], name: "index_captain_inboxes_on_captain_assistant_id_and_inbox_id", unique: true
    t.index ["captain_assistant_id"], name: "index_captain_inboxes_on_captain_assistant_id"
    t.index ["inbox_id"], name: "index_captain_inboxes_on_inbox_id"
  end

  create_table "captain_scenarios", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.text "instruction"
    t.jsonb "tools", default: []
    t.boolean "enabled", default: true, null: false
    t.bigint "assistant_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_captain_scenarios_on_account_id"
    t.index ["assistant_id", "enabled"], name: "index_captain_scenarios_on_assistant_id_and_enabled"
    t.index ["assistant_id"], name: "index_captain_scenarios_on_assistant_id"
    t.index ["enabled"], name: "index_captain_scenarios_on_enabled"
  end

  create_table "categories", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "portal_id", null: false
    t.string "name"
    t.text "description"
    t.integer "position"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "locale", default: "en"
    t.string "slug", null: false
    t.bigint "parent_category_id"
    t.bigint "associated_category_id"
    t.string "icon", default: ""
    t.string "icon_color", default: ""
    t.index ["associated_category_id"], name: "index_categories_on_associated_category_id"
    t.index ["locale", "account_id"], name: "index_categories_on_locale_and_account_id"
    t.index ["locale"], name: "index_categories_on_locale"
    t.index ["parent_category_id"], name: "index_categories_on_parent_category_id"
    t.index ["slug", "locale", "portal_id"], name: "index_categories_on_slug_and_locale_and_portal_id", unique: true
  end

  create_table "channel_api", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "webhook_url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "identifier"
    t.string "hmac_token"
    t.boolean "hmac_mandatory", default: false
    t.jsonb "additional_attributes", default: {}
    t.string "secret"
    t.index ["hmac_token"], name: "index_channel_api_on_hmac_token", unique: true
    t.index ["identifier"], name: "index_channel_api_on_identifier", unique: true
  end

  create_table "channel_email", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "email", null: false
    t.string "forward_to_email", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "imap_enabled", default: false
    t.string "imap_address", default: ""
    t.integer "imap_port", default: 0
    t.string "imap_login", default: ""
    t.string "imap_password", default: ""
    t.boolean "imap_enable_ssl", default: true
    t.boolean "smtp_enabled", default: false
    t.string "smtp_address", default: ""
    t.integer "smtp_port", default: 0
    t.string "smtp_login", default: ""
    t.string "smtp_password", default: ""
    t.string "smtp_domain", default: ""
    t.boolean "smtp_enable_starttls_auto", default: true
    t.string "smtp_authentication", default: "login"
    t.string "smtp_openssl_verify_mode", default: "none"
    t.boolean "smtp_enable_ssl_tls", default: false
    t.jsonb "provider_config", default: {}
    t.string "provider"
    t.boolean "verified_for_sending", default: false, null: false
    t.string "imap_authentication", default: "plain"
    t.index ["email"], name: "index_channel_email_on_email", unique: true
    t.index ["forward_to_email"], name: "index_channel_email_on_forward_to_email", unique: true
  end

  create_table "channel_facebook_pages", id: :serial, force: :cascade do |t|
    t.string "page_id", null: false
    t.string "user_access_token", null: false
    t.string "page_access_token", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "instagram_id"
    t.index ["page_id", "account_id"], name: "index_channel_facebook_pages_on_page_id_and_account_id", unique: true
    t.index ["page_id"], name: "index_channel_facebook_pages_on_page_id"
  end

  create_table "channel_instagram", force: :cascade do |t|
    t.string "access_token", null: false
    t.datetime "expires_at", null: false
    t.integer "account_id", null: false
    t.string "instagram_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["instagram_id"], name: "index_channel_instagram_on_instagram_id", unique: true
  end

  create_table "channel_line", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "line_channel_id", null: false
    t.string "line_channel_secret", null: false
    t.string "line_channel_token", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["line_channel_id"], name: "index_channel_line_on_line_channel_id", unique: true
  end

  create_table "channel_simulator", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "website_token"
    t.string "pubsub_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_channel_simulator_on_account_id"
    t.index ["pubsub_token"], name: "index_channel_simulator_on_pubsub_token", unique: true
    t.index ["website_token"], name: "index_channel_simulator_on_website_token", unique: true
  end

  create_table "channel_sms", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "phone_number", null: false
    t.string "provider", default: "default"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["phone_number"], name: "index_channel_sms_on_phone_number", unique: true
  end

  create_table "channel_telegram", force: :cascade do |t|
    t.string "bot_name"
    t.integer "account_id", null: false
    t.string "bot_token", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["bot_token"], name: "index_channel_telegram_on_bot_token", unique: true
  end

  create_table "channel_tiktok", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "business_id", null: false
    t.string "access_token", null: false
    t.datetime "expires_at", null: false
    t.string "refresh_token", null: false
    t.datetime "refresh_token_expires_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["business_id"], name: "index_channel_tiktok_on_business_id", unique: true
  end

  create_table "channel_twilio_sms", force: :cascade do |t|
    t.string "phone_number"
    t.string "auth_token", null: false
    t.string "account_sid", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "medium", default: 0
    t.string "messaging_service_sid"
    t.string "api_key_sid"
    t.jsonb "content_templates", default: {}
    t.datetime "content_templates_last_updated"
    t.boolean "voice_enabled", default: false, null: false
    t.string "twiml_app_sid"
    t.string "api_key_secret"
    t.jsonb "provider_config", default: {}
    t.index ["account_sid", "phone_number"], name: "index_channel_twilio_sms_on_account_sid_and_phone_number", unique: true
    t.index ["messaging_service_sid"], name: "index_channel_twilio_sms_on_messaging_service_sid", unique: true
    t.index ["phone_number"], name: "index_channel_twilio_sms_on_phone_number", unique: true
  end

  create_table "channel_twitter_profiles", force: :cascade do |t|
    t.string "profile_id", null: false
    t.string "twitter_access_token", null: false
    t.string "twitter_access_token_secret", null: false
    t.integer "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "tweets_enabled", default: true
    t.index ["account_id", "profile_id"], name: "index_channel_twitter_profiles_on_account_id_and_profile_id", unique: true
  end

  create_table "channel_web_widgets", id: :serial, force: :cascade do |t|
    t.string "website_url"
    t.integer "account_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "website_token"
    t.string "widget_color", default: "#1f93ff"
    t.string "welcome_title"
    t.string "welcome_tagline"
    t.integer "feature_flags", default: 7, null: false
    t.integer "reply_time", default: 0
    t.string "hmac_token"
    t.boolean "pre_chat_form_enabled", default: false
    t.jsonb "pre_chat_form_options", default: {}
    t.boolean "hmac_mandatory", default: false
    t.boolean "continuity_via_email", default: true, null: false
    t.text "allowed_domains", default: ""
    t.index ["hmac_token"], name: "index_channel_web_widgets_on_hmac_token", unique: true
    t.index ["website_token"], name: "index_channel_web_widgets_on_website_token", unique: true
  end

  create_table "channel_whatsapp", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "phone_number", null: false
    t.string "provider", default: "default"
    t.jsonb "provider_config", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "message_templates", default: {}
    t.datetime "message_templates_last_updated", precision: nil
    t.jsonb "provider_connection", default: {}
    t.boolean "reconnection_enabled"
    t.index ["phone_number"], name: "index_channel_whatsapp_on_phone_number", unique: true
    t.index ["provider_connection"], name: "index_channel_whatsapp_provider_connection", where: "((provider)::text = ANY (ARRAY[('baileys'::character varying)::text, ('zapi'::character varying)::text]))", using: :gin
  end

  create_table "clinic_installments", force: :cascade do |t|
    t.bigint "clinic_invoice_id", null: false
    t.integer "number", default: 1, null: false
    t.date "due_on", null: false
    t.integer "amount_cents", default: 0, null: false
    t.integer "paid_cents", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_invoice_id"], name: "index_clinic_installments_on_clinic_invoice_id"
    t.index ["due_on"], name: "index_clinic_installments_on_due_on"
  end

  create_table "clinic_insurance_plans", force: :cascade do |t|
    t.bigint "clinic_insurer_id", null: false
    t.string "name", null: false
    t.string "code"
    t.string "kind"
    t.string "integration_code"
    t.text "notes"
    t.boolean "excluded", default: false, null: false
    t.string "exclusion_reason"
    t.boolean "active", default: true, null: false
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "integration_name"
    t.index ["clinic_insurer_id"], name: "index_clinic_insurance_plans_on_clinic_insurer_id"
  end

  create_table "clinic_insurer_procedure_exclusions", force: :cascade do |t|
    t.bigint "clinic_insurer_id", null: false
    t.bigint "clinic_procedure_id", null: false
    t.string "notes"
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_insurer_id", "clinic_procedure_id"], name: "index_clinic_insurer_procedure_exclusions_unique", unique: true
    t.index ["clinic_procedure_id"], name: "index_clinic_insurer_procedure_exclusions_on_procedure"
  end

  create_table "clinic_insurers", force: :cascade do |t|
    t.bigint "clinic_unit_id", null: false
    t.string "name", null: false
    t.string "ans_code"
    t.string "integration_code"
    t.text "notes"
    t.string "plans_scope", default: "all", null: false
    t.boolean "active", default: true, null: false
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "card_min_digits"
    t.integer "card_max_digits"
    t.boolean "card_validity_required", default: false, null: false
    t.integer "payment_term_days"
    t.string "procedures_scope", default: "listed", null: false
    t.string "integration_name"
    t.index ["clinic_unit_id"], name: "index_clinic_insurers_on_clinic_unit_id"
  end

  create_table "clinic_invoice_items", force: :cascade do |t|
    t.bigint "clinic_invoice_id", null: false
    t.bigint "appointment_procedure_id"
    t.string "description", null: false
    t.integer "amount_cents", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["appointment_procedure_id"], name: "index_clinic_invoice_items_on_appointment_procedure_id"
    t.index ["clinic_invoice_id"], name: "index_clinic_invoice_items_on_clinic_invoice_id"
  end

  create_table "clinic_invoices", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "clinic_unit_id", null: false
    t.integer "payer_kind", default: 0, null: false
    t.bigint "patient_id"
    t.bigint "clinic_insurer_id"
    t.string "source_type"
    t.bigint "source_id"
    t.date "competence_month"
    t.string "description"
    t.integer "total_cents", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.bigint "created_by_id"
    t.datetime "canceled_at"
    t.bigint "canceled_by_id"
    t.text "cancel_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_clinic_invoices_on_account_id"
    t.index ["clinic_insurer_id", "competence_month"], name: "index_clinic_invoices_on_insurer_month", unique: true, where: "(status <> 3)"
    t.index ["clinic_unit_id"], name: "index_clinic_invoices_on_clinic_unit_id"
    t.index ["patient_id"], name: "index_clinic_invoices_on_patient_id"
    t.index ["source_type", "source_id"], name: "index_clinic_invoices_on_source"
  end

  create_table "clinic_payments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "clinic_installment_id", null: false
    t.integer "amount_cents", null: false
    t.string "payment_method", null: false
    t.string "card_brand"
    t.date "paid_on", null: false
    t.bigint "received_by_id"
    t.text "notes"
    t.datetime "canceled_at"
    t.bigint "canceled_by_id"
    t.text "cancel_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_clinic_payments_on_account_id"
    t.index ["clinic_installment_id"], name: "index_clinic_payments_on_clinic_installment_id"
  end

  create_table "clinic_price_tables", force: :cascade do |t|
    t.bigint "clinic_unit_id", null: false
    t.string "name", null: false
    t.string "notes"
    t.boolean "active", default: true, null: false
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_unit_id", "name"], name: "index_clinic_price_tables_on_clinic_unit_id_and_name", unique: true
  end

  create_table "clinic_private_payment_methods", force: :cascade do |t|
    t.bigint "clinic_unit_id", null: false
    t.string "payment_method", null: false
    t.string "notes"
    t.string "integration_code"
    t.boolean "active", default: true, null: false
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_unit_id", "payment_method"], name: "idx_on_clinic_unit_id_payment_method_084a38df66", unique: true
  end

  create_table "clinic_procedure_categories", force: :cascade do |t|
    t.bigint "clinic_unit_id", null: false
    t.bigint "procedure_category_kind_id", null: false
    t.string "name"
    t.text "description"
    t.boolean "requires_specific_professional", default: false, null: false
    t.boolean "active", default: true, null: false
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_unit_id"], name: "index_clinic_procedure_categories_on_clinic_unit_id"
    t.index ["procedure_category_kind_id"], name: "idx_on_procedure_category_kind_id_817a067e6c"
  end

  create_table "clinic_procedure_coverages", force: :cascade do |t|
    t.bigint "clinic_procedure_id", null: false
    t.bigint "clinic_insurer_id", null: false
    t.bigint "clinic_insurance_plan_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_insurance_plan_id"], name: "index_clinic_procedure_coverages_on_clinic_insurance_plan_id"
    t.index ["clinic_insurer_id"], name: "index_clinic_procedure_coverages_on_clinic_insurer_id"
    t.index ["clinic_procedure_id", "clinic_insurer_id", "clinic_insurance_plan_id"], name: "index_clinic_procedure_coverages_unique", unique: true, nulls_not_distinct: true
    t.index ["clinic_procedure_id"], name: "index_clinic_procedure_coverages_on_clinic_procedure_id"
  end

  create_table "clinic_procedure_prices", force: :cascade do |t|
    t.bigint "clinic_procedure_id", null: false
    t.bigint "clinic_price_table_id", null: false
    t.string "price_state", null: false
    t.integer "amount_cents"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_price_table_id"], name: "index_clinic_procedure_prices_on_clinic_price_table_id"
    t.index ["clinic_procedure_id", "clinic_price_table_id"], name: "index_clinic_procedure_prices_unique", unique: true
    t.index ["clinic_procedure_id"], name: "index_clinic_procedure_prices_on_clinic_procedure_id"
  end

  create_table "clinic_procedures", force: :cascade do |t|
    t.bigint "clinic_unit_id", null: false
    t.bigint "clinic_procedure_category_id"
    t.string "name", null: false
    t.string "integration_code"
    t.string "tuss_code"
    t.integer "duration_minutes"
    t.string "price_state", default: "unset", null: false
    t.integer "base_price_cents"
    t.string "price_note"
    t.text "description"
    t.text "notes"
    t.text "patient_guidance"
    t.boolean "requires_specific_professional", default: false, null: false
    t.boolean "ai_bookable", default: true, null: false
    t.boolean "active", default: true, null: false
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "integration_name"
    t.index ["clinic_procedure_category_id"], name: "index_clinic_procedures_on_clinic_procedure_category_id"
    t.index ["clinic_unit_id"], name: "index_clinic_procedures_on_clinic_unit_id"
  end

  create_table "clinic_search_entries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "entity_type", null: false
    t.bigint "entity_id", null: false
    t.bigint "clinic_unit_id"
    t.string "titulo", null: false
    t.text "texto", null: false
    t.jsonb "refs", default: {}, null: false
    t.virtual "fts", type: :tsvector, as: "to_tsvector('portuguese'::regconfig, f_unaccent((((titulo)::text || ' '::text) || texto)))", stored: true
    t.vector "embedding", limit: 1536
    t.string "content_digest", null: false
    t.string "embedded_digest"
    t.datetime "embedded_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "f_unaccent((titulo)::text) gin_trgm_ops", name: "index_clinic_search_entries_titulo_trgm", using: :gin
    t.index "f_unaccent(texto) gin_trgm_ops", name: "index_clinic_search_entries_texto_trgm", using: :gin
    t.index ["account_id", "entity_type", "entity_id", "clinic_unit_id"], name: "index_clinic_search_entries_unique", unique: true, nulls_not_distinct: true
    t.index ["account_id", "entity_type"], name: "index_clinic_search_entries_on_account_id_and_entity_type"
    t.index ["clinic_unit_id"], name: "index_clinic_search_entries_on_clinic_unit_id"
    t.index ["embedding"], name: "index_clinic_search_entries_on_embedding", opclass: :vector_cosine_ops, using: :hnsw
    t.index ["fts"], name: "index_clinic_search_entries_on_fts", using: :gin
  end

  create_table "clinic_unit_business_hours", force: :cascade do |t|
    t.bigint "clinic_unit_id", null: false
    t.integer "weekday", null: false
    t.boolean "active", default: false, null: false
    t.time "opens_at"
    t.time "closes_at"
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_unit_id", "weekday"], name: "index_clinic_unit_business_hours_on_clinic_unit_id_and_weekday", unique: true
  end

  create_table "clinic_unit_differentials", force: :cascade do |t|
    t.bigint "clinic_unit_id", null: false
    t.string "category", null: false
    t.string "text", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_unit_id"], name: "index_clinic_unit_differentials_on_clinic_unit_id"
  end

  create_table "clinic_units", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "email"
    t.string "zip_code"
    t.string "street"
    t.string "number"
    t.string "complement"
    t.string "neighborhood"
    t.string "city"
    t.string "state"
    t.string "maps_url"
    t.string "references", default: [], null: false, array: true
    t.string "instagram_url"
    t.string "website_url"
    t.jsonb "phones", default: [], null: false
    t.boolean "telemedicine", default: false, null: false
    t.string "other_scope_items", default: [], null: false, array: true
    t.string "not_performed", default: [], null: false, array: true
    t.string "not_performed_state", default: "unset", null: false
    t.jsonb "infrastructure", default: {}, null: false
    t.jsonb "other_facilities", default: [], null: false
    t.integer "arrival_advance_minutes"
    t.integer "min_booking_notice_minutes"
    t.integer "late_tolerance_minutes"
    t.string "required_booking_fields", default: [], null: false, array: true
    t.string "custom_booking_fields", default: [], null: false, array: true
    t.text "critical_rules", default: [], null: false, array: true
    t.text "specific_rules", default: [], null: false, array: true
    t.text "rescheduling_rules", default: [], null: false, array: true
    t.string "rescheduling_policy_state", default: "unset", null: false
    t.text "cancellation_rules", default: [], null: false, array: true
    t.string "cancellation_policy_state", default: "unset", null: false
    t.text "no_show_rules", default: [], null: false, array: true
    t.string "no_show_policy_state", default: "unset", null: false
    t.text "patient_guidance", default: [], null: false, array: true
    t.string "timezone", default: "America/Sao_Paulo", null: false
    t.string "integration_code"
    t.string "legacy_id"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "insurance_acceptance", default: "unset", null: false
    t.string "integration_name"
    t.index ["account_id", "legacy_id"], name: "index_clinic_units_on_account_id_and_legacy_id", unique: true, where: "(legacy_id IS NOT NULL)"
    t.index ["account_id"], name: "index_clinic_units_on_account_id"
  end

  create_table "clinical_form_templates", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.string "kind", null: false
    t.jsonb "fields", default: [], null: false
    t.text "body"
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_clinical_form_templates_on_account_id"
  end

  create_table "clinical_record_addenda", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "clinical_record_id", null: false
    t.bigint "professional_id", null: false
    t.text "content", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_clinical_record_addenda_on_account_id"
    t.index ["clinical_record_id"], name: "index_clinical_record_addenda_on_clinical_record_id"
    t.index ["professional_id"], name: "index_clinical_record_addenda_on_professional_id"
  end

  create_table "clinical_records", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "patient_id", null: false
    t.bigint "professional_id", null: false
    t.bigint "appointment_id"
    t.bigint "clinical_form_template_id"
    t.string "kind", null: false
    t.string "title", null: false
    t.jsonb "fields", default: [], null: false
    t.text "content"
    t.integer "status", default: 0, null: false
    t.datetime "finalized_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_clinical_records_on_account_id"
    t.index ["appointment_id"], name: "index_clinical_records_on_appointment_id"
    t.index ["clinical_form_template_id"], name: "index_clinical_records_on_clinical_form_template_id"
    t.index ["patient_id"], name: "index_clinical_records_on_patient_id"
    t.index ["professional_id"], name: "index_clinical_records_on_professional_id"
  end

  create_table "commercial_offers", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "created_by_id"
    t.string "public_token", null: false
    t.string "status", default: "sent", null: false
    t.datetime "expires_at", null: false
    t.jsonb "items", default: [], null: false
    t.jsonb "blocks", default: {}, null: false
    t.integer "amount", default: 0, null: false
    t.integer "pix_amount", default: 0, null: false
    t.integer "max_installments", default: 1, null: false
    t.string "payment_method"
    t.integer "installments", default: 1, null: false
    t.integer "charge_amount"
    t.string "inter_txid"
    t.text "inter_pix_payload"
    t.string "asaas_installment_id"
    t.string "asaas_invoice_url"
    t.string "paid_via"
    t.datetime "terms_accepted_at"
    t.datetime "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_commercial_offers_on_account_id"
    t.index ["asaas_installment_id"], name: "index_commercial_offers_on_asaas_installment_id"
    t.index ["created_by_id"], name: "index_commercial_offers_on_created_by_id"
    t.index ["inter_txid"], name: "index_commercial_offers_on_inter_txid", unique: true, where: "(inter_txid IS NOT NULL)"
    t.index ["public_token"], name: "index_commercial_offers_on_public_token", unique: true
    t.index ["status", "expires_at"], name: "index_commercial_offers_on_status_and_expires_at"
  end

  create_table "commercial_record_accesses", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "role"
    t.string "action", null: false
    t.bigint "account_id"
    t.bigint "sales_quote_id"
    t.string "record_type"
    t.bigint "record_id"
    t.string "ip_address"
    t.datetime "created_at", null: false
    t.index ["account_id", "created_at"], name: "index_commercial_record_accesses_on_account"
    t.index ["sales_quote_id", "created_at"], name: "index_commercial_record_accesses_on_quote"
    t.index ["user_id", "created_at"], name: "index_commercial_record_accesses_on_user"
  end

  create_table "companies", force: :cascade do |t|
    t.string "name", null: false
    t.string "domain"
    t.text "description"
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "contacts_count", default: 0, null: false
    t.jsonb "additional_attributes", default: {}
    t.jsonb "custom_attributes", default: {}
    t.datetime "last_activity_at", precision: nil
    t.index ["account_id", "domain"], name: "index_companies_on_account_and_domain", unique: true, where: "(domain IS NOT NULL)"
    t.index ["account_id"], name: "index_companies_on_account_id"
    t.index ["name", "account_id"], name: "index_companies_on_name_and_account_id"
  end

  create_table "contact_inboxes", force: :cascade do |t|
    t.bigint "contact_id"
    t.bigint "inbox_id"
    t.text "source_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hmac_verified", default: false
    t.string "pubsub_token"
    t.datetime "whatsapp_missing_checked_at"
    t.index ["contact_id"], name: "index_contact_inboxes_on_contact_id"
    t.index ["inbox_id", "source_id"], name: "index_contact_inboxes_on_inbox_id_and_source_id", unique: true
    t.index ["inbox_id"], name: "index_contact_inboxes_on_inbox_id"
    t.index ["pubsub_token"], name: "index_contact_inboxes_on_pubsub_token", unique: true
    t.index ["source_id"], name: "index_contact_inboxes_on_source_id"
  end

  create_table "contacts", id: :serial, force: :cascade do |t|
    t.string "name", default: ""
    t.string "email"
    t.string "phone_number"
    t.integer "account_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.jsonb "additional_attributes", default: {}
    t.string "identifier"
    t.jsonb "custom_attributes", default: {}
    t.datetime "last_activity_at", precision: nil
    t.integer "contact_type", default: 0
    t.string "middle_name", default: ""
    t.string "last_name", default: ""
    t.string "location", default: ""
    t.string "country_code", default: ""
    t.boolean "blocked", default: false, null: false
    t.bigint "company_id"
    t.integer "group_type", default: 0, null: false
    t.bigint "language_id"
    t.boolean "marketing_opt_out", default: false, null: false
    t.datetime "marketing_opt_out_at"
    t.string "marketing_opt_out_source"
    t.boolean "ai_disabled", default: false, null: false
    t.datetime "ai_disabled_at"
    t.bigint "ai_disabled_by_id"
    t.index "lower((email)::text), account_id", name: "index_contacts_on_lower_email_account_id"
    t.index ["account_id", "contact_type"], name: "index_contacts_on_account_id_and_contact_type"
    t.index ["account_id", "email", "phone_number", "identifier"], name: "index_contacts_on_nonempty_fields", where: "(((email)::text <> ''::text) OR ((phone_number)::text <> ''::text) OR ((identifier)::text <> ''::text))"
    t.index ["account_id", "group_type"], name: "index_contacts_on_account_id_and_group_type"
    t.index ["account_id", "last_activity_at"], name: "index_contacts_on_account_id_and_last_activity_at", order: { last_activity_at: "DESC NULLS LAST" }
    t.index ["account_id", "marketing_opt_out"], name: "index_contacts_on_account_id_and_marketing_opt_out"
    t.index ["account_id"], name: "index_contacts_on_account_id"
    t.index ["account_id"], name: "index_resolved_contact_account_id", where: "(((email)::text <> ''::text) OR ((phone_number)::text <> ''::text) OR ((identifier)::text <> ''::text))"
    t.index ["blocked"], name: "index_contacts_on_blocked"
    t.index ["company_id"], name: "index_contacts_on_company_id"
    t.index ["email", "account_id"], name: "uniq_email_per_account_contact", unique: true
    t.index ["identifier", "account_id"], name: "uniq_identifier_per_account_contact", unique: true
    t.index ["language_id"], name: "index_contacts_on_language_id"
    t.index ["name", "email", "phone_number", "identifier"], name: "index_contacts_on_name_email_phone_number_identifier", opclass: :gin_trgm_ops, using: :gin
    t.index ["phone_number", "account_id"], name: "index_contacts_on_phone_number_and_account_id"
  end

  create_table "conversation_participants", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "conversation_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_conversation_participants_on_account_id"
    t.index ["conversation_id"], name: "index_conversation_participants_on_conversation_id"
    t.index ["user_id", "conversation_id"], name: "index_conversation_participants_on_user_id_and_conversation_id", unique: true
    t.index ["user_id"], name: "index_conversation_participants_on_user_id"
  end

  create_table "conversations", id: :serial, force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "inbox_id", null: false
    t.integer "status", default: 0, null: false
    t.integer "assignee_id"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.bigint "contact_id", null: false
    t.integer "display_id", null: false
    t.datetime "contact_last_seen_at", precision: nil
    t.datetime "agent_last_seen_at", precision: nil
    t.jsonb "additional_attributes", default: {}
    t.bigint "contact_inbox_id"
    t.uuid "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.string "identifier"
    t.datetime "last_activity_at", precision: nil, default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.bigint "team_id"
    t.bigint "campaign_id"
    t.datetime "snoozed_until", precision: nil
    t.jsonb "custom_attributes", default: {}
    t.datetime "assignee_last_seen_at", precision: nil
    t.datetime "first_reply_created_at", precision: nil
    t.integer "priority"
    t.bigint "sla_policy_id"
    t.datetime "waiting_since"
    t.text "cached_label_list"
    t.bigint "assignee_agent_bot_id"
    t.integer "group_type", default: 0, null: false
    t.text "summary"
    t.bigint "funnel_stage_id"
    t.boolean "ai_enabled", default: true, null: false
    t.string "origem"
    t.bigint "loss_reason_id"
    t.datetime "status_changed_at"
    t.index ["account_id", "created_at", "id"], name: "idx_conversations_account_created_id"
    t.index ["account_id", "display_id"], name: "index_conversations_on_account_id_and_display_id", unique: true
    t.index ["account_id", "funnel_stage_id"], name: "index_conversations_on_account_id_and_funnel_stage_id"
    t.index ["account_id", "group_type"], name: "index_conversations_on_account_id_and_group_type"
    t.index ["account_id", "id"], name: "index_conversations_on_id_and_account_id"
    t.index ["account_id", "inbox_id", "status", "assignee_id"], name: "conv_acid_inbid_stat_asgnid_idx"
    t.index ["account_id", "origem"], name: "index_conversations_on_account_id_and_origem"
    t.index ["account_id", "status", "last_activity_at"], name: "index_conversations_on_account_status_last_activity", order: { last_activity_at: :desc }
    t.index ["account_id"], name: "index_conversations_on_account_id"
    t.index ["assignee_id", "account_id"], name: "index_conversations_on_assignee_id_and_account_id"
    t.index ["campaign_id"], name: "index_conversations_on_campaign_id"
    t.index ["contact_id"], name: "index_conversations_on_contact_id"
    t.index ["contact_inbox_id"], name: "index_conversations_on_contact_inbox_id"
    t.index ["first_reply_created_at"], name: "index_conversations_on_first_reply_created_at"
    t.index ["funnel_stage_id"], name: "index_conversations_on_funnel_stage_id"
    t.index ["identifier", "account_id"], name: "index_conversations_on_identifier_and_account_id"
    t.index ["inbox_id", "group_type"], name: "index_conversations_on_inbox_id_and_group_type"
    t.index ["inbox_id"], name: "index_conversations_on_inbox_id"
    t.index ["loss_reason_id"], name: "index_conversations_on_loss_reason_id"
    t.index ["priority"], name: "index_conversations_on_priority"
    t.index ["status", "account_id"], name: "index_conversations_on_status_and_account_id"
    t.index ["status", "priority"], name: "index_conversations_on_status_and_priority"
    t.index ["team_id"], name: "index_conversations_on_team_id"
    t.index ["uuid"], name: "index_conversations_on_uuid", unique: true
    t.index ["waiting_since"], name: "index_conversations_on_waiting_since"
  end

  create_table "conversion_event_dispatches", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversion_event_id", null: false
    t.bigint "conversation_id", null: false
    t.integer "provider", null: false
    t.integer "status", default: 0, null: false
    t.string "event_id", null: false
    t.jsonb "payload", default: {}, null: false
    t.jsonb "response", default: {}, null: false
    t.integer "attempts", default: 0, null: false
    t.datetime "last_attempted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "marketing_pixel_id"
    t.index "provider, event_id, COALESCE(marketing_pixel_id, (0)::bigint)", name: "index_dispatches_on_provider_event_id_and_pixel", unique: true
    t.index ["account_id", "status"], name: "index_conversion_event_dispatches_on_account_id_and_status"
    t.index ["conversation_id"], name: "index_conversion_event_dispatches_on_conversation_id"
    t.index ["conversion_event_id", "conversation_id"], name: "idx_on_conversion_event_id_conversation_id_43f6b9e96e"
    t.index ["conversion_event_id"], name: "index_conversion_event_dispatches_on_conversion_event_id"
    t.index ["marketing_pixel_id"], name: "index_conversion_event_dispatches_on_marketing_pixel_id"
  end

  create_table "conversion_events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "trigger_type", null: false
    t.jsonb "trigger_config", default: {}, null: false
    t.string "meta_event_name"
    t.string "google_event_name"
    t.boolean "enabled", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "enabled"], name: "index_conversion_events_on_account_id_and_enabled"
    t.index ["account_id", "name"], name: "index_conversion_events_on_account_id_and_name", unique: true
    t.index ["account_id", "trigger_type"], name: "index_conversion_events_on_account_id_and_trigger_type"
  end

  create_table "copilot_messages", force: :cascade do |t|
    t.bigint "copilot_thread_id", null: false
    t.bigint "account_id", null: false
    t.jsonb "message", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "message_type", default: 0
    t.index ["account_id"], name: "index_copilot_messages_on_account_id"
    t.index ["copilot_thread_id"], name: "index_copilot_messages_on_copilot_thread_id"
  end

  create_table "copilot_threads", force: :cascade do |t|
    t.string "title", null: false
    t.bigint "user_id", null: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "assistant_id"
    t.index ["account_id"], name: "index_copilot_threads_on_account_id"
    t.index ["assistant_id"], name: "index_copilot_threads_on_assistant_id"
    t.index ["user_id"], name: "index_copilot_threads_on_user_id"
  end

  create_table "csat_survey_responses", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "message_id", null: false
    t.integer "rating", null: false
    t.text "feedback_message"
    t.bigint "contact_id", null: false
    t.bigint "assigned_agent_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "csat_review_notes"
    t.datetime "review_notes_updated_at"
    t.bigint "review_notes_updated_by_id"
    t.index ["account_id"], name: "index_csat_survey_responses_on_account_id"
    t.index ["assigned_agent_id"], name: "index_csat_survey_responses_on_assigned_agent_id"
    t.index ["contact_id"], name: "index_csat_survey_responses_on_contact_id"
    t.index ["conversation_id"], name: "index_csat_survey_responses_on_conversation_id"
    t.index ["message_id"], name: "index_csat_survey_responses_on_message_id", unique: true
    t.index ["review_notes_updated_by_id"], name: "index_csat_survey_responses_on_review_notes_updated_by_id"
  end

  create_table "custom_attribute_definitions", force: :cascade do |t|
    t.string "attribute_display_name"
    t.string "attribute_key"
    t.integer "attribute_display_type", default: 0
    t.integer "default_value"
    t.integer "attribute_model", default: 0
    t.bigint "account_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "attribute_description"
    t.jsonb "attribute_values", default: []
    t.string "regex_pattern"
    t.string "regex_cue"
    t.boolean "sensitive", default: false, null: false
    t.index ["account_id"], name: "index_custom_attribute_definitions_on_account_id"
    t.index ["attribute_key", "attribute_model", "account_id"], name: "attribute_key_model_index", unique: true
  end

  create_table "custom_filters", force: :cascade do |t|
    t.string "name", null: false
    t.integer "filter_type", default: 0, null: false
    t.jsonb "query", default: "{}", null: false
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "visibility", default: 0, null: false
    t.index ["account_id", "filter_type", "visibility", "user_id"], name: "index_custom_filters_on_account_type_visibility_user"
    t.index ["account_id"], name: "index_custom_filters_on_account_id"
    t.index ["user_id"], name: "index_custom_filters_on_user_id"
  end

  create_table "custom_roles", force: :cascade do |t|
    t.string "name"
    t.string "description"
    t.bigint "account_id", null: false
    t.text "permissions", default: [], array: true
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_custom_roles_on_account_id"
  end

  create_table "dashboard_apps", force: :cascade do |t|
    t.string "title", null: false
    t.jsonb "content", default: []
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "show_on_sidebar", default: false, null: false
    t.index ["account_id"], name: "index_dashboard_apps_on_account_id"
    t.index ["user_id"], name: "index_dashboard_apps_on_user_id"
  end

  create_table "dashboard_migration_runs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "super_admin_id"
    t.boolean "apply", default: false, null: false
    t.string "status", default: "running", null: false
    t.jsonb "report", default: {}, null: false
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_dashboard_migration_runs_on_account_id"
    t.index ["super_admin_id"], name: "index_dashboard_migration_runs_on_super_admin_id"
  end

  create_table "data_imports", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "data_type", null: false
    t.integer "status", default: 0, null: false
    t.text "processing_errors"
    t.integer "total_records"
    t.integer "processed_records"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_data_imports_on_account_id"
  end

  create_table "email_templates", force: :cascade do |t|
    t.string "name", null: false
    t.text "body", null: false
    t.integer "account_id"
    t.integer "template_type", default: 1
    t.integer "locale", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["name", "account_id"], name: "index_email_templates_on_name_and_account_id", unique: true
  end

  create_table "erp_sources", force: :cascade do |t|
    t.string "name", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "fields", default: [], null: false
    t.string "api_url"
    t.index ["name"], name: "index_erp_sources_on_name", unique: true
  end

  create_table "field_versions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "versionable_type", null: false
    t.bigint "versionable_id", null: false
    t.string "field", null: false
    t.jsonb "value", null: false
    t.string "actor_type", null: false
    t.bigint "actor_id"
    t.string "actor_label"
    t.string "source", null: false
    t.datetime "created_at", null: false
    t.index ["account_id"], name: "index_field_versions_on_account_id"
    t.index ["versionable_type", "versionable_id", "field", "created_at"], name: "index_field_versions_on_versionable_and_field"
  end

  create_table "flow_execution_events", force: :cascade do |t|
    t.bigint "flow_execution_id", null: false
    t.bigint "account_id", null: false
    t.bigint "conversation_id"
    t.string "node_id"
    t.string "node_type"
    t.string "kind", null: false
    t.jsonb "data", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["created_at"], name: "index_flow_execution_events_on_created_at"
    t.index ["flow_execution_id"], name: "index_flow_execution_events_on_flow_execution_id"
  end

  create_table "flow_executions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "flow_id", null: false
    t.bigint "flow_version_id", null: false
    t.bigint "conversation_id"
    t.bigint "contact_id"
    t.integer "status", default: 0, null: false
    t.string "current_node_id"
    t.string "waiting_for"
    t.datetime "due_at"
    t.datetime "reminder_due_at"
    t.integer "attempts", default: 0, null: false
    t.jsonb "context", default: {}, null: false
    t.boolean "takeover", default: false, null: false
    t.boolean "ai_enabled_before", default: true, null: false
    t.bigint "last_message_id"
    t.string "started_by", null: false
    t.string "ended_reason"
    t.datetime "started_at", null: false
    t.datetime "ended_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "started_at"], name: "index_flow_executions_on_account_id_and_started_at"
    t.index ["account_id"], name: "index_flow_executions_on_account_id"
    t.index ["contact_id", "flow_id", "started_at"], name: "index_flow_executions_on_contact_id_and_flow_id_and_started_at"
    t.index ["conversation_id", "started_at"], name: "index_flow_executions_on_conversation_id_and_started_at"
    t.index ["conversation_id"], name: "uniq_flow_executions_takeover_conversation", unique: true, where: "(takeover AND (status = ANY (ARRAY[0, 1, 2])))"
    t.index ["flow_id", "status"], name: "index_flow_executions_on_flow_id_and_status"
    t.index ["flow_version_id"], name: "index_flow_executions_on_flow_version_id"
    t.index ["status", "due_at"], name: "index_flow_executions_on_status_and_due_at"
    t.index ["status", "reminder_due_at"], name: "index_flow_executions_on_status_and_reminder_due_at"
  end

  create_table "flow_folders", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "parent_id"
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_flow_folders_on_account_id"
    t.index ["parent_id"], name: "index_flow_folders_on_parent_id"
  end

  create_table "flow_variables", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "key", null: false
    t.text "value", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "key"], name: "index_flow_variables_on_account_id_and_key", unique: true
  end

  create_table "flow_versions", force: :cascade do |t|
    t.bigint "flow_id", null: false
    t.integer "number", null: false
    t.jsonb "graph", default: {}, null: false
    t.jsonb "trigger", default: {}, null: false
    t.jsonb "settings", default: {}, null: false
    t.boolean "test", default: false, null: false
    t.bigint "published_by_id"
    t.datetime "published_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["flow_id"], name: "index_flow_versions_on_flow_id"
  end

  create_table "flows", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "description"
    t.integer "status", default: 0, null: false
    t.jsonb "trigger", default: {}, null: false
    t.jsonb "settings", default: {}, null: false
    t.jsonb "draft_graph", default: {}, null: false
    t.text "secrets"
    t.bigint "published_version_id"
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.string "webhook_token"
    t.datetime "last_scheduled_at"
    t.integer "lock_version", default: 0, null: false
    t.datetime "activated_at"
    t.datetime "draft_updated_at"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "folder_id"
    t.string "tags", default: [], null: false, array: true
    t.datetime "archived_at"
    t.datetime "auto_paused_at"
    t.string "auto_paused_reason"
    t.index ["account_id"], name: "index_flows_on_account_id"
    t.index ["folder_id"], name: "index_flows_on_folder_id"
    t.index ["webhook_token"], name: "index_flows_on_webhook_token", unique: true
  end

  create_table "folders", force: :cascade do |t|
    t.integer "account_id", null: false
    t.integer "category_id", null: false
    t.string "name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "follow_ups", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "message_id"
    t.string "run_id", null: false
    t.integer "step", null: false
    t.integer "delay_minutes", null: false
    t.integer "delivery_status", default: 0, null: false
    t.integer "outcome", default: 0, null: false
    t.text "error_message"
    t.datetime "processed_at"
    t.datetime "outcome_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "created_at"], name: "index_follow_ups_on_account_id_and_created_at"
    t.index ["conversation_id", "run_id", "step"], name: "index_follow_ups_on_conversation_id_and_run_id_and_step", unique: true
    t.index ["inbox_id"], name: "index_follow_ups_on_inbox_id"
  end

  create_table "funnel_stage_changes", id: :uuid, default: -> { "gen_random_uuid()" }, force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "inbox_id", null: false
    t.bigint "contact_id", null: false
    t.integer "conversation_id", null: false
    t.string "previous_stage"
    t.string "new_stage", null: false
    t.integer "cycle", default: 1, null: false
    t.text "reason"
    t.string "source"
    t.bigint "user_id"
    t.datetime "created_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.bigint "loss_reason_id"
    t.bigint "appointment_id"
    t.index ["account_id", "conversation_id", "created_at"], name: "index_funnel_stage_changes_on_account_conv_created"
    t.index ["appointment_id"], name: "index_funnel_stage_changes_on_appointment_id", where: "(appointment_id IS NOT NULL)"
    t.index ["contact_id"], name: "index_funnel_stage_changes_on_contact_id"
    t.index ["conversation_id"], name: "index_funnel_stage_changes_on_conversation_id"
    t.index ["loss_reason_id"], name: "index_funnel_stage_changes_on_loss_reason_id"
    t.index ["user_id"], name: "index_funnel_stage_changes_on_user_id", where: "(user_id IS NOT NULL)"
  end

  create_table "funnel_stages", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.integer "position", default: 0, null: false
    t.boolean "closed", default: false, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "color", null: false
    t.boolean "requires_loss_reason", default: false, null: false
    t.boolean "chart_visible", default: true, null: false
    t.string "chart_group"
    t.string "chart_display_name"
    t.index ["name"], name: "index_funnel_stages_on_name", unique: true
    t.index ["position"], name: "index_funnel_stages_on_position"
  end

  create_table "group_members", force: :cascade do |t|
    t.bigint "group_contact_id", null: false
    t.bigint "contact_id", null: false
    t.integer "role", default: 0, null: false
    t.boolean "is_active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["contact_id"], name: "index_group_members_on_contact_id"
    t.index ["group_contact_id", "contact_id"], name: "index_group_members_on_group_contact_id_and_contact_id", unique: true
    t.index ["group_contact_id", "is_active"], name: "index_group_members_on_group_contact_id_and_is_active"
    t.index ["group_contact_id"], name: "index_group_members_on_group_contact_id"
  end

  create_table "inbox_ai_off_hours", force: :cascade do |t|
    t.bigint "inbox_id", null: false
    t.integer "day_of_week", null: false
    t.integer "from_minutes", null: false
    t.integer "to_minutes", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["inbox_id"], name: "index_inbox_ai_off_hours_on_inbox_id"
  end

  create_table "inbox_assignment_policies", force: :cascade do |t|
    t.bigint "inbox_id", null: false
    t.bigint "assignment_policy_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["assignment_policy_id"], name: "index_inbox_assignment_policies_on_assignment_policy_id"
    t.index ["inbox_id"], name: "index_inbox_assignment_policies_on_inbox_id", unique: true
  end

  create_table "inbox_capacity_limits", force: :cascade do |t|
    t.bigint "agent_capacity_policy_id", null: false
    t.bigint "inbox_id", null: false
    t.integer "conversation_limit", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_capacity_policy_id", "inbox_id"], name: "idx_on_agent_capacity_policy_id_inbox_id_71c7ec4caf", unique: true
    t.index ["agent_capacity_policy_id"], name: "index_inbox_capacity_limits_on_agent_capacity_policy_id"
    t.index ["inbox_id"], name: "index_inbox_capacity_limits_on_inbox_id"
  end

  create_table "inbox_members", id: :serial, force: :cascade do |t|
    t.integer "user_id", null: false
    t.integer "inbox_id", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.index ["inbox_id", "user_id"], name: "index_inbox_members_on_inbox_id_and_user_id", unique: true
    t.index ["inbox_id"], name: "index_inbox_members_on_inbox_id"
  end

  create_table "inbox_signatures", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "inbox_id", null: false
    t.text "message_signature", null: false
    t.string "signature_position", default: "top", null: false
    t.string "signature_separator", default: "blank", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["inbox_id"], name: "index_inbox_signatures_on_inbox_id"
    t.index ["user_id", "inbox_id"], name: "index_inbox_signatures_on_user_id_and_inbox_id", unique: true
  end

  create_table "inboxes", id: :serial, force: :cascade do |t|
    t.integer "channel_id", null: false
    t.integer "account_id", null: false
    t.string "name", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "channel_type"
    t.boolean "enable_auto_assignment", default: true
    t.boolean "greeting_enabled", default: false
    t.string "greeting_message"
    t.string "email_address"
    t.boolean "working_hours_enabled", default: false
    t.string "out_of_office_message"
    t.string "timezone", default: "America/Sao_Paulo"
    t.boolean "enable_email_collect", default: true
    t.boolean "csat_survey_enabled", default: false
    t.boolean "allow_messages_after_resolved", default: true
    t.jsonb "auto_assignment_config", default: {}
    t.boolean "lock_to_single_conversation", default: true, null: false
    t.bigint "portal_id"
    t.integer "sender_name_type", default: 0, null: false
    t.string "business_name"
    t.jsonb "csat_config", default: {}, null: false
    t.boolean "split_messages"
    t.boolean "secretary_enabled", default: false, null: false
    t.boolean "ai_schedule_enabled", default: false, null: false
    t.bigint "ai_schedule_team_id"
    t.boolean "ai_paused", default: false, null: false
    t.boolean "drop_assignee_outside_team_on_reopen", default: false, null: false
    t.index ["account_id"], name: "index_inboxes_on_account_id"
    t.index ["ai_schedule_team_id"], name: "index_inboxes_on_ai_schedule_team_id"
    t.index ["channel_id", "channel_type"], name: "index_inboxes_on_channel_id_and_channel_type"
    t.index ["portal_id"], name: "index_inboxes_on_portal_id"
  end

  create_table "installation_configs", force: :cascade do |t|
    t.string "name", null: false
    t.jsonb "serialized_value", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "locked", default: true, null: false
    t.index ["name", "created_at"], name: "index_installation_configs_on_name_and_created_at", unique: true
    t.index ["name"], name: "index_installation_configs_on_name", unique: true
  end

  create_table "integrations_hooks", force: :cascade do |t|
    t.integer "status", default: 1
    t.integer "inbox_id"
    t.integer "account_id"
    t.string "app_id"
    t.integer "hook_type", default: 0
    t.string "reference_id"
    t.string "access_token"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "settings", default: {}
  end

  create_table "internal_chat_categories", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "name"], name: "index_internal_chat_categories_on_account_id_and_name", unique: true
    t.index ["account_id", "position"], name: "index_internal_chat_categories_on_account_id_and_position"
    t.index ["account_id"], name: "index_internal_chat_categories_on_account_id"
  end

  create_table "internal_chat_channel_agents", force: :cascade do |t|
    t.bigint "internal_chat_channel_id", null: false
    t.bigint "virtual_clinic_agent_id", null: false
    t.bigint "added_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["added_by_id"], name: "index_internal_chat_channel_agents_on_added_by_id"
    t.index ["internal_chat_channel_id", "virtual_clinic_agent_id"], name: "idx_ic_channel_agents_channel_agent", unique: true
    t.index ["virtual_clinic_agent_id"], name: "index_internal_chat_channel_agents_on_virtual_clinic_agent_id"
  end

  create_table "internal_chat_channel_members", force: :cascade do |t|
    t.bigint "internal_chat_channel_id", null: false
    t.bigint "user_id", null: false
    t.integer "role", default: 0, null: false
    t.boolean "muted", default: false, null: false
    t.datetime "last_read_at"
    t.boolean "favorited", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hidden", default: false, null: false
    t.index ["internal_chat_channel_id", "user_id"], name: "idx_ic_channel_members_channel_user", unique: true
    t.index ["user_id", "favorited"], name: "idx_ic_channel_members_user_favorited"
    t.index ["user_id"], name: "index_internal_chat_channel_members_on_user_id"
  end

  create_table "internal_chat_channel_teams", force: :cascade do |t|
    t.bigint "internal_chat_channel_id", null: false
    t.bigint "team_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["internal_chat_channel_id", "team_id"], name: "idx_ic_channel_teams_channel_team", unique: true
    t.index ["team_id"], name: "index_internal_chat_channel_teams_on_team_id"
  end

  create_table "internal_chat_channels", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "category_id"
    t.string "name"
    t.text "description"
    t.integer "channel_type", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.bigint "created_by_id"
    t.datetime "last_activity_at", null: false
    t.integer "messages_count", default: 0
    t.uuid "uuid", default: -> { "gen_random_uuid()" }, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "f_unaccent((name)::text) gin_trgm_ops", name: "idx_ic_channels_name_unaccent_trgm", using: :gin
    t.index "f_unaccent(description) gin_trgm_ops", name: "idx_ic_channels_description_unaccent_trgm", using: :gin
    t.index ["account_id", "category_id"], name: "index_internal_chat_channels_on_account_id_and_category_id"
    t.index ["account_id", "channel_type"], name: "index_internal_chat_channels_on_account_id_and_channel_type"
    t.index ["account_id", "status"], name: "index_internal_chat_channels_on_account_id_and_status"
    t.index ["account_id"], name: "index_internal_chat_channels_on_account_id"
    t.index ["category_id"], name: "index_internal_chat_channels_on_category_id"
    t.index ["uuid"], name: "index_internal_chat_channels_on_uuid", unique: true
  end

  create_table "internal_chat_drafts", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "internal_chat_channel_id", null: false
    t.text "content", null: false
    t.bigint "parent_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_internal_chat_drafts_on_account_id"
    t.index ["internal_chat_channel_id"], name: "idx_ic_drafts_channel"
    t.index ["user_id", "internal_chat_channel_id", "parent_id"], name: "idx_ic_drafts_user_channel_thread", unique: true, where: "(parent_id IS NOT NULL)"
    t.index ["user_id", "internal_chat_channel_id"], name: "idx_ic_drafts_user_channel_root", unique: true, where: "(parent_id IS NULL)"
    t.index ["user_id", "updated_at"], name: "idx_ic_drafts_user_updated"
    t.index ["user_id"], name: "index_internal_chat_drafts_on_user_id"
  end

  create_table "internal_chat_message_attachments", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "internal_chat_message_id", null: false
    t.integer "file_type", default: 0, null: false
    t.string "external_url"
    t.string "extension"
    t.jsonb "meta", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_internal_chat_message_attachments_on_account_id"
    t.index ["internal_chat_message_id"], name: "idx_ic_msg_attachments_message"
  end

  create_table "internal_chat_messages", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "internal_chat_channel_id", null: false
    t.bigint "sender_id"
    t.text "content"
    t.integer "content_type", default: 0, null: false
    t.bigint "parent_id"
    t.jsonb "content_attributes", default: {}
    t.string "echo_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "replies_count", default: 0, null: false
    t.bigint "sender_agent_id"
    t.index "f_unaccent(content) gin_trgm_ops", name: "idx_ic_messages_content_unaccent_trgm", using: :gin
    t.index ["account_id", "created_at"], name: "idx_ic_messages_account_created"
    t.index ["account_id"], name: "index_internal_chat_messages_on_account_id"
    t.index ["internal_chat_channel_id", "created_at"], name: "idx_ic_messages_channel_created"
    t.index ["internal_chat_channel_id"], name: "index_internal_chat_messages_on_internal_chat_channel_id"
    t.index ["parent_id"], name: "index_internal_chat_messages_on_parent_id"
    t.index ["sender_agent_id"], name: "index_internal_chat_messages_on_sender_agent_id"
    t.index ["sender_id"], name: "index_internal_chat_messages_on_sender_id"
  end

  create_table "internal_chat_poll_options", force: :cascade do |t|
    t.bigint "internal_chat_poll_id", null: false
    t.string "text", null: false
    t.string "emoji"
    t.string "image_url"
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.integer "votes_count", default: 0, null: false
    t.index ["internal_chat_poll_id", "position"], name: "idx_ic_poll_options_poll_pos"
    t.index ["internal_chat_poll_id"], name: "idx_ic_poll_options_poll"
  end

  create_table "internal_chat_poll_votes", force: :cascade do |t|
    t.bigint "internal_chat_poll_option_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.index ["internal_chat_poll_option_id", "user_id"], name: "idx_ic_poll_votes_option_user", unique: true
    t.index ["internal_chat_poll_option_id"], name: "idx_ic_poll_votes_option"
    t.index ["user_id"], name: "index_internal_chat_poll_votes_on_user_id"
  end

  create_table "internal_chat_polls", force: :cascade do |t|
    t.bigint "internal_chat_message_id", null: false
    t.string "question", null: false
    t.boolean "multiple_choice", default: false, null: false
    t.boolean "public_results", default: true, null: false
    t.boolean "allow_revote", default: true, null: false
    t.datetime "expires_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["internal_chat_message_id"], name: "idx_ic_polls_message"
    t.index ["internal_chat_message_id"], name: "idx_ic_polls_message_unique", unique: true
  end

  create_table "internal_chat_reactions", force: :cascade do |t|
    t.bigint "internal_chat_message_id", null: false
    t.bigint "user_id", null: false
    t.string "emoji", null: false
    t.datetime "created_at", null: false
    t.index ["internal_chat_message_id", "user_id", "emoji"], name: "idx_ic_reactions_message_user_emoji", unique: true
    t.index ["internal_chat_message_id"], name: "idx_ic_reactions_message"
    t.index ["user_id"], name: "index_internal_chat_reactions_on_user_id"
  end

  create_table "labels", force: :cascade do |t|
    t.string "title"
    t.text "description"
    t.string "color", default: "#1f93ff", null: false
    t.boolean "show_on_sidebar"
    t.bigint "account_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_labels_on_account_id"
    t.index ["title", "account_id"], name: "index_labels_on_title_and_account_id", unique: true
  end

  create_table "languages", force: :cascade do |t|
    t.string "code", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["code"], name: "index_languages_on_code", unique: true
    t.index ["position"], name: "index_languages_on_position"
  end

  create_table "leaves", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.date "start_date", null: false
    t.date "end_date", null: false
    t.integer "leave_type", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.text "reason"
    t.bigint "approved_by_id"
    t.datetime "approved_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "status"], name: "index_leaves_on_account_id_and_status"
    t.index ["account_id"], name: "index_leaves_on_account_id"
    t.index ["approved_by_id"], name: "index_leaves_on_approved_by_id"
    t.index ["user_id"], name: "index_leaves_on_user_id"
  end

  create_table "license_renewals", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "sales_quote_id"
    t.date "due_on", null: false
    t.integer "amount", null: false
    t.integer "status", default: 0, null: false
    t.string "stripe_invoice_id"
    t.string "hosted_invoice_url"
    t.string "paid_via"
    t.datetime "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "payment_method"
    t.string "public_token"
    t.integer "amount_override"
    t.string "override_reason"
    t.datetime "boleto_enabled_at"
    t.datetime "card_recurring_enabled_at"
    t.string "inter_txid"
    t.text "inter_pix_payload"
    t.string "asaas_installment_id"
    t.string "asaas_invoice_url"
    t.string "stripe_checkout_session_id"
    t.jsonb "reminders_sent", default: {}, null: false
    t.bigint "sales_contract_id"
    t.datetime "cancelled_at"
    t.string "cancel_reason"
    t.datetime "terms_accepted_at"
    t.string "billing_cycle"
    t.index ["account_id"], name: "index_license_renewals_on_account_id"
    t.index ["asaas_installment_id"], name: "index_license_renewals_on_asaas_installment_id"
    t.index ["inter_txid"], name: "index_license_renewals_on_inter_txid", unique: true, where: "(inter_txid IS NOT NULL)"
    t.index ["public_token"], name: "index_license_renewals_on_public_token", unique: true
    t.index ["sales_quote_id"], name: "index_license_renewals_on_sales_quote_id"
    t.index ["status", "due_on"], name: "index_license_renewals_on_status_and_due_on"
  end

  create_table "login_events", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "account_id"
    t.integer "role"
    t.string "ip_address"
    t.string "user_agent"
    t.string "browser_name"
    t.string "browser_version"
    t.string "platform_name"
    t.string "platform_version"
    t.string "device_name"
    t.string "city"
    t.string "country"
    t.string "country_code"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "created_at"], name: "index_login_events_on_account_id_and_created_at", order: { created_at: :desc }
    t.index ["user_id", "created_at"], name: "index_login_events_on_user_id_and_created_at", order: { created_at: :desc }
  end

  create_table "loss_reasons", force: :cascade do |t|
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "ai_context"
    t.boolean "ai_fallback", default: false, null: false
    t.index ["ai_fallback"], name: "index_loss_reasons_on_ai_fallback", unique: true, where: "ai_fallback"
    t.index ["name"], name: "index_loss_reasons_on_name", unique: true
    t.index ["position"], name: "index_loss_reasons_on_position"
  end

  create_table "macros", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "visibility", default: 0
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.jsonb "actions", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_macros_on_account_id"
  end

  create_table "marketing_ad_accounts", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "marketing_integration_id", null: false
    t.string "external_id", null: false
    t.string "name"
    t.string "currency"
    t.boolean "enabled", default: true, null: false
    t.datetime "last_synced_at"
    t.string "last_sync_status"
    t.text "last_sync_error"
    t.integer "last_rows_synced"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_marketing_ad_accounts_on_account_id"
    t.index ["marketing_integration_id", "external_id"], name: "index_marketing_ad_accounts_on_integration_and_external_id", unique: true
  end

  create_table "marketing_integrations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "provider", null: false
    t.integer "status", default: 0, null: false
    t.text "credentials_ciphertext"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "provider"], name: "index_marketing_integrations_on_account_and_provider", unique: true
    t.index ["status"], name: "index_marketing_integrations_on_status"
  end

  create_table "marketing_pixels", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "marketing_integration_id", null: false
    t.string "name", null: false
    t.string "pixel_id", null: false
    t.text "access_token"
    t.string "test_event_code"
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_marketing_pixels_on_account_id"
    t.index ["marketing_integration_id", "pixel_id"], name: "idx_on_marketing_integration_id_pixel_id_59ec8c3570", unique: true
  end

  create_table "mentions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.datetime "mentioned_at", precision: nil, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "seen_at"
    t.bigint "mentioned_by_id"
    t.index ["account_id"], name: "index_mentions_on_account_id"
    t.index ["conversation_id"], name: "index_mentions_on_conversation_id"
    t.index ["user_id", "account_id"], name: "index_mentions_unseen_on_user_and_account", where: "(seen_at IS NULL)"
    t.index ["user_id", "conversation_id"], name: "index_mentions_on_user_id_and_conversation_id", unique: true
    t.index ["user_id"], name: "index_mentions_on_user_id"
  end

  create_table "messages", id: :serial, force: :cascade do |t|
    t.text "content"
    t.integer "account_id", null: false
    t.integer "inbox_id", null: false
    t.integer "conversation_id", null: false
    t.integer "message_type", null: false
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.boolean "private", default: false, null: false
    t.integer "status", default: 0
    t.text "source_id"
    t.integer "content_type", default: 0, null: false
    t.json "content_attributes", default: {}
    t.string "sender_type"
    t.bigint "sender_id"
    t.jsonb "external_source_ids", default: {}
    t.jsonb "additional_attributes", default: {}
    t.text "processed_message_content"
    t.jsonb "sentiment", default: {}
    t.index "((additional_attributes -> 'campaign_id'::text))", name: "index_messages_on_additional_attributes_campaign_id", using: :gin
    t.index ["account_id", "content_type", "created_at"], name: "idx_messages_account_content_created"
    t.index ["account_id", "created_at", "message_type"], name: "index_messages_on_account_created_type"
    t.index ["account_id", "created_at"], name: "index_messages_on_account_created_campaign", where: "((message_type = 1) AND ((additional_attributes ->> 'campaign_id'::text) IS NOT NULL))"
    t.index ["account_id", "inbox_id"], name: "index_messages_on_account_id_and_inbox_id"
    t.index ["account_id", "sender_type", "sender_id", "conversation_id"], name: "idx_messages_account_sender_senderid_conversation"
    t.index ["account_id"], name: "index_messages_on_account_id"
    t.index ["content"], name: "index_messages_on_content", opclass: :gin_trgm_ops, using: :gin
    t.index ["conversation_id", "account_id", "message_type", "created_at"], name: "index_messages_on_conversation_account_type_created"
    t.index ["conversation_id"], name: "index_messages_on_conversation_id"
    t.index ["created_at"], name: "index_messages_on_created_at"
    t.index ["inbox_id"], name: "index_messages_on_inbox_id"
    t.index ["sender_type", "sender_id"], name: "index_messages_on_sender_type_and_sender_id"
    t.index ["source_id"], name: "index_messages_on_source_id"
  end

  create_table "notes", force: :cascade do |t|
    t.text "content", null: false
    t.bigint "account_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "user_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_notes_on_account_id"
    t.index ["contact_id"], name: "index_notes_on_contact_id"
    t.index ["user_id"], name: "index_notes_on_user_id"
  end

  create_table "notification_settings", force: :cascade do |t|
    t.integer "account_id"
    t.integer "user_id"
    t.integer "email_flags", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "push_flags", default: 0, null: false
    t.index ["account_id", "user_id"], name: "by_account_user", unique: true
  end

  create_table "notification_subscriptions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.integer "subscription_type", null: false
    t.jsonb "subscription_attributes", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.text "identifier"
    t.index ["identifier"], name: "index_notification_subscriptions_on_identifier", unique: true
    t.index ["user_id"], name: "index_notification_subscriptions_on_user_id"
  end

  create_table "notifications", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.integer "notification_type", null: false
    t.string "primary_actor_type", null: false
    t.bigint "primary_actor_id", null: false
    t.string "secondary_actor_type"
    t.bigint "secondary_actor_id"
    t.datetime "read_at", precision: nil
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.datetime "snoozed_until"
    t.datetime "last_activity_at", default: -> { "CURRENT_TIMESTAMP" }
    t.jsonb "meta", default: {}
    t.index ["account_id"], name: "index_notifications_on_account_id"
    t.index ["last_activity_at"], name: "index_notifications_on_last_activity_at"
    t.index ["primary_actor_type", "primary_actor_id"], name: "uniq_primary_actor_per_account_notifications"
    t.index ["secondary_actor_type", "secondary_actor_id"], name: "uniq_secondary_actor_per_account_notifications"
    t.index ["user_id", "account_id", "snoozed_until", "read_at"], name: "idx_notifications_performance"
    t.index ["user_id"], name: "index_notifications_on_user_id"
  end

  create_table "oauth_access_grants", force: :cascade do |t|
    t.bigint "resource_owner_id", null: false
    t.bigint "application_id", null: false
    t.string "token", null: false
    t.integer "expires_in", null: false
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.string "code_challenge"
    t.string "code_challenge_method"
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.index ["application_id"], name: "index_oauth_access_grants_on_application_id"
    t.index ["resource_owner_id"], name: "index_oauth_access_grants_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_grants_on_token", unique: true
  end

  create_table "oauth_access_tokens", force: :cascade do |t|
    t.bigint "resource_owner_id"
    t.bigint "application_id", null: false
    t.string "token", null: false
    t.string "refresh_token"
    t.integer "expires_in"
    t.string "scopes"
    t.string "previous_refresh_token", default: "", null: false
    t.datetime "created_at", null: false
    t.datetime "revoked_at"
    t.index ["application_id"], name: "index_oauth_access_tokens_on_application_id"
    t.index ["refresh_token"], name: "index_oauth_access_tokens_on_refresh_token", unique: true
    t.index ["resource_owner_id"], name: "index_oauth_access_tokens_on_resource_owner_id"
    t.index ["token"], name: "index_oauth_access_tokens_on_token", unique: true
  end

  create_table "oauth_applications", force: :cascade do |t|
    t.string "name", null: false
    t.string "uid", null: false
    t.string "secret"
    t.text "redirect_uri", null: false
    t.string "scopes", default: "", null: false
    t.boolean "confidential", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["uid"], name: "index_oauth_applications_on_uid", unique: true
  end

  create_table "operations_notification_acks", force: :cascade do |t|
    t.bigint "operations_notification_id", null: false
    t.bigint "user_id", null: false
    t.bigint "account_id", null: false
    t.datetime "acknowledged_at", null: false
    t.string "ip"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_operations_notification_acks_on_account_id"
    t.index ["operations_notification_id", "user_id"], name: "idx_ops_notif_acks_unique", unique: true
  end

  create_table "operations_notifications", force: :cascade do |t|
    t.string "title", null: false
    t.text "body", null: false
    t.integer "severity", default: 0, null: false
    t.integer "scope_type", default: 0, null: false
    t.integer "audience_type", default: 0, null: false
    t.integer "trigger_kind", default: 0, null: false
    t.datetime "published_at"
    t.datetime "expires_at"
    t.bigint "created_by_id", null: false
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "account_ids", default: [], null: false, array: true
    t.bigint "audience_user_ids", default: [], null: false, array: true
    t.string "subject_type"
    t.bigint "subject_id"
    t.index ["account_ids"], name: "index_operations_notifications_on_account_ids", using: :gin
    t.index ["audience_user_ids"], name: "index_operations_notifications_on_audience_user_ids", using: :gin
    t.index ["created_by_id"], name: "index_operations_notifications_on_created_by_id"
    t.index ["deleted_at"], name: "index_operations_notifications_on_deleted_at"
    t.index ["expires_at"], name: "index_operations_notifications_on_expires_at"
    t.index ["published_at"], name: "index_operations_notifications_on_published_at"
    t.index ["subject_type", "subject_id"], name: "index_operations_notifications_on_subject"
  end

  create_table "patient_insurances", force: :cascade do |t|
    t.bigint "patient_id", null: false
    t.bigint "insurer_id", null: false
    t.bigint "insurance_plan_id"
    t.string "card_number", null: false
    t.date "card_valid_until"
    t.boolean "primary", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "holder_name"
    t.index ["insurance_plan_id"], name: "index_patient_insurances_on_insurance_plan_id"
    t.index ["insurer_id"], name: "index_patient_insurances_on_insurer_id"
    t.index ["patient_id", "insurer_id", "card_number"], name: "index_patient_insurances_on_card", unique: true
  end

  create_table "patients", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "contact_id"
    t.string "full_name", null: false
    t.string "phone_number"
    t.string "email"
    t.string "cpf"
    t.date "birth_date"
    t.string "health_insurance"
    t.string "patient_id_erp"
    t.text "info"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "record_number"
    t.integer "sex"
    t.string "social_name"
    t.string "zip_code"
    t.string "street"
    t.string "address_number"
    t.string "complement"
    t.string "neighborhood"
    t.string "city"
    t.string "state"
    t.text "alerts"
    t.index ["account_id", "cpf"], name: "index_patients_on_account_id_and_cpf"
    t.index ["account_id", "phone_number"], name: "index_patients_on_account_id_and_phone_number"
    t.index ["account_id", "record_number"], name: "index_patients_on_account_id_and_record_number", unique: true, where: "(record_number IS NOT NULL)"
    t.index ["contact_id"], name: "index_patients_on_contact_id", unique: true
  end

  create_table "pipeline_entries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "pipeline_id", null: false
    t.bigint "contact_id", null: false
    t.bigint "pipeline_stage_id", null: false
    t.datetime "stage_entered_at", null: false
    t.datetime "closed_at"
    t.integer "source", default: 0, null: false
    t.bigint "added_by_id"
    t.string "origin_type"
    t.bigint "origin_id"
    t.bigint "loss_reason_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "pipeline_stage_id"], name: "index_pipeline_entries_on_account_id_and_pipeline_stage_id"
    t.index ["added_by_id"], name: "index_pipeline_entries_on_added_by_id"
    t.index ["contact_id"], name: "index_pipeline_entries_on_contact_id"
    t.index ["loss_reason_id"], name: "index_pipeline_entries_on_loss_reason_id"
    t.index ["origin_type", "origin_id"], name: "index_pipeline_entries_on_origin"
    t.index ["pipeline_id", "contact_id"], name: "index_pipeline_entries_one_open_per_contact", unique: true, where: "(closed_at IS NULL)"
    t.index ["pipeline_id", "pipeline_stage_id", "stage_entered_at"], name: "index_pipeline_entries_on_board"
  end

  create_table "pipeline_entry_events", force: :cascade do |t|
    t.bigint "pipeline_entry_id", null: false
    t.bigint "pipeline_id", null: false
    t.bigint "from_stage_id"
    t.bigint "to_stage_id"
    t.bigint "user_id"
    t.string "source", null: false
    t.text "reason"
    t.bigint "loss_reason_id"
    t.datetime "created_at", null: false
    t.index ["from_stage_id"], name: "index_pipeline_entry_events_on_from_stage_id"
    t.index ["loss_reason_id"], name: "index_pipeline_entry_events_on_loss_reason_id"
    t.index ["pipeline_entry_id"], name: "index_pipeline_entry_events_on_pipeline_entry_id"
    t.index ["pipeline_id"], name: "index_pipeline_entry_events_on_pipeline_id"
    t.index ["to_stage_id"], name: "index_pipeline_entry_events_on_to_stage_id"
    t.index ["user_id"], name: "index_pipeline_entry_events_on_user_id"
  end

  create_table "pipeline_stages", force: :cascade do |t|
    t.bigint "pipeline_id", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.integer "kind", default: 0, null: false
    t.string "color", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["pipeline_id", "name"], name: "index_pipeline_stages_on_pipeline_id_and_name", unique: true
    t.index ["pipeline_id"], name: "index_pipeline_stages_on_pipeline_id"
  end

  create_table "pipelines", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.integer "position", default: 0, null: false
    t.datetime "archived_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "restart_on_won", default: false, null: false
    t.index ["account_id", "name"], name: "index_pipelines_on_account_id_and_name", unique: true
    t.index ["account_id"], name: "index_pipelines_on_account_id"
  end

  create_table "plan_upgrade_events", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.integer "kind", null: false
    t.string "screen", null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "created_at"], name: "index_plan_upgrade_events_on_account_id_and_created_at"
    t.index ["user_id"], name: "index_plan_upgrade_events_on_user_id"
  end

  create_table "platform_app_permissibles", force: :cascade do |t|
    t.bigint "platform_app_id", null: false
    t.string "permissible_type", null: false
    t.bigint "permissible_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["permissible_type", "permissible_id"], name: "index_platform_app_permissibles_on_permissibles"
    t.index ["platform_app_id", "permissible_id", "permissible_type"], name: "unique_permissibles_index", unique: true
    t.index ["platform_app_id"], name: "index_platform_app_permissibles_on_platform_app_id"
  end

  create_table "platform_apps", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "platform_banners", force: :cascade do |t|
    t.text "banner_message", null: false
    t.integer "banner_type", default: 0, null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "portals", force: :cascade do |t|
    t.integer "account_id", null: false
    t.string "name", null: false
    t.string "slug", null: false
    t.string "custom_domain"
    t.string "color"
    t.string "homepage_link"
    t.string "page_title"
    t.text "header_text"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "config", default: {"allowed_locales" => ["en"]}
    t.boolean "archived", default: false
    t.bigint "channel_web_widget_id"
    t.jsonb "ssl_settings", default: {}, null: false
    t.text "custom_head_html"
    t.text "custom_body_html"
    t.index ["channel_web_widget_id"], name: "index_portals_on_channel_web_widget_id"
    t.index ["custom_domain"], name: "index_portals_on_custom_domain", unique: true
    t.index ["slug"], name: "index_portals_on_slug", unique: true
  end

  create_table "portals_members", id: false, force: :cascade do |t|
    t.bigint "portal_id", null: false
    t.bigint "user_id", null: false
    t.index ["portal_id", "user_id"], name: "index_portals_members_on_portal_id_and_user_id", unique: true
    t.index ["portal_id"], name: "index_portals_members_on_portal_id"
    t.index ["user_id"], name: "index_portals_members_on_user_id"
  end

  create_table "price_adjustment_items", force: :cascade do |t|
    t.bigint "price_adjustment_id", null: false
    t.bigint "account_id", null: false
    t.string "stripe_subscription_id", null: false
    t.string "stripe_subscription_item_id"
    t.integer "quantity", default: 1, null: false
    t.integer "old_amount", null: false
    t.integer "new_amount"
    t.date "first_invoice_on"
    t.integer "status", default: 0, null: false
    t.datetime "emailed_at"
    t.jsonb "recipients", default: [], null: false
    t.datetime "applied_at"
    t.string "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_price_adjustment_items_on_account_id"
    t.index ["price_adjustment_id"], name: "index_price_adjustment_items_on_price_adjustment_id"
  end

  create_table "price_adjustments", force: :cascade do |t|
    t.string "stripe_product_id", null: false
    t.string "product_name"
    t.integer "old_unit_amount", null: false
    t.integer "new_unit_amount", null: false
    t.string "currency", default: "brl", null: false
    t.date "effective_on", null: false
    t.date "notify_on", null: false
    t.integer "status", default: 0, null: false
    t.bigint "created_by_id"
    t.datetime "notified_at"
    t.datetime "applied_at"
    t.datetime "cancelled_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_price_adjustments_on_created_by_id"
    t.index ["status", "notify_on"], name: "index_price_adjustments_on_status_and_notify_on"
  end

  create_table "procedure_category_kinds", force: :cascade do |t|
    t.string "key", null: false
    t.string "name", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["key"], name: "index_procedure_category_kinds_on_key", unique: true
  end

  create_table "professional_prices", force: :cascade do |t|
    t.bigint "professional_unit_id", null: false
    t.bigint "clinic_procedure_id", null: false
    t.bigint "clinic_insurer_id"
    t.bigint "clinic_insurance_plan_id"
    t.string "price_state", null: false
    t.integer "amount_cents"
    t.string "notes"
    t.boolean "active", default: true, null: false
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "clinic_price_table_id"
    t.index ["clinic_insurance_plan_id"], name: "index_professional_prices_on_clinic_insurance_plan_id"
    t.index ["clinic_insurer_id"], name: "index_professional_prices_on_clinic_insurer_id"
    t.index ["clinic_price_table_id"], name: "index_professional_prices_on_clinic_price_table_id"
    t.index ["clinic_procedure_id"], name: "index_professional_prices_on_clinic_procedure_id"
    t.index ["professional_unit_id", "clinic_procedure_id", "clinic_insurer_id", "clinic_insurance_plan_id", "clinic_price_table_id"], name: "index_professional_prices_unique", unique: true, nulls_not_distinct: true
  end

  create_table "professional_schedules", force: :cascade do |t|
    t.bigint "professional_unit_id", null: false
    t.integer "weekday", null: false
    t.time "starts_at", null: false
    t.time "ends_at", null: false
    t.string "note"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["professional_unit_id"], name: "index_professional_schedules_on_professional_unit_id"
  end

  create_table "professional_specialties", force: :cascade do |t|
    t.bigint "professional_id", null: false
    t.bigint "specialty_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["professional_id", "specialty_id"], name: "idx_on_professional_id_specialty_id_ca72e4c38d", unique: true
    t.index ["specialty_id"], name: "index_professional_specialties_on_specialty_id"
  end

  create_table "professional_unit_insurers", force: :cascade do |t|
    t.bigint "professional_unit_id", null: false
    t.bigint "clinic_insurer_id", null: false
    t.boolean "excluded", default: false, null: false
    t.string "exclusion_reason"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_insurer_id"], name: "index_professional_unit_insurers_on_clinic_insurer_id"
    t.index ["professional_unit_id", "clinic_insurer_id"], name: "index_professional_unit_insurers_unique", unique: true
  end

  create_table "professional_units", force: :cascade do |t|
    t.bigint "professional_id", null: false
    t.bigint "clinic_unit_id", null: false
    t.string "insurers_scope", default: "all", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_unit_id"], name: "index_professional_units_on_clinic_unit_id"
    t.index ["professional_id", "clinic_unit_id"], name: "index_professional_units_on_professional_id_and_clinic_unit_id", unique: true
  end

  create_table "professionals", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "prefix"
    t.string "name", null: false
    t.string "integration_code"
    t.string "council"
    t.string "council_number"
    t.string "council_uf"
    t.string "rqe"
    t.string "age_scope", default: "unset", null: false
    t.integer "min_age"
    t.integer "max_age"
    t.string "age_note"
    t.text "education", default: [], null: false, array: true
    t.text "differentials", default: [], null: false, array: true
    t.text "experiences", default: [], null: false, array: true
    t.text "symptoms", default: [], null: false, array: true
    t.text "conditions", default: [], null: false, array: true
    t.text "when_to_seek"
    t.string "instagram_url"
    t.string "private_payment_note"
    t.string "absence_reason"
    t.string "absence_note"
    t.string "color"
    t.bigint "user_id"
    t.boolean "active", default: true, null: false
    t.string "legacy_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "sees_all_medical_records", default: false, null: false
    t.index ["account_id", "user_id"], name: "index_professionals_on_account_id_and_user_id", unique: true, where: "(user_id IS NOT NULL)"
    t.string "integration_name"
    t.index ["account_id"], name: "index_professionals_on_account_id"
  end

  create_table "quote_events", force: :cascade do |t|
    t.bigint "quote_id", null: false
    t.string "event", null: false
    t.string "actor_type"
    t.bigint "actor_id"
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["quote_id"], name: "index_quote_events_on_quote_id"
  end

  create_table "quote_items", force: :cascade do |t|
    t.bigint "quote_id", null: false
    t.bigint "clinic_procedure_id"
    t.string "name", null: false
    t.integer "quantity", default: 1, null: false
    t.integer "unit_amount_cents", default: 0, null: false
    t.integer "total_cents", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["clinic_procedure_id"], name: "index_quote_items_on_clinic_procedure_id"
    t.index ["quote_id"], name: "index_quote_items_on_quote_id"
  end

  create_table "quotes", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "clinic_unit_id", null: false
    t.bigint "patient_id", null: false
    t.bigint "conversation_id"
    t.bigint "professional_id"
    t.integer "number", null: false
    t.integer "status", default: 0, null: false
    t.date "valid_until", null: false
    t.integer "subtotal_cents", default: 0, null: false
    t.string "discount_kind", default: "amount", null: false
    t.decimal "discount_percent", precision: 5, scale: 2
    t.integer "discount_cents", default: 0, null: false
    t.integer "total_cents", default: 0, null: false
    t.integer "installments_count", default: 1, null: false
    t.string "suggested_method"
    t.string "public_token", null: false
    t.datetime "sent_at"
    t.datetime "viewed_at"
    t.datetime "approved_at"
    t.integer "approved_via"
    t.bigint "approved_by_id"
    t.datetime "executed_at"
    t.text "notes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "number"], name: "index_quotes_on_account_id_and_number", unique: true
    t.index ["clinic_unit_id"], name: "index_quotes_on_clinic_unit_id"
    t.index ["conversation_id"], name: "index_quotes_on_conversation_id"
    t.index ["patient_id"], name: "index_quotes_on_patient_id"
    t.index ["professional_id"], name: "index_quotes_on_professional_id"
    t.index ["public_token"], name: "index_quotes_on_public_token", unique: true
    t.index ["status", "valid_until"], name: "index_quotes_on_status_and_valid_until"
  end

  create_table "recurring_scheduled_messages", force: :cascade do |t|
    t.text "content"
    t.jsonb "template_params", default: {}
    t.jsonb "recurrence_rule", default: {}, null: false
    t.integer "status", default: 0, null: false
    t.integer "occurrences_sent", default: 0, null: false
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "inbox_id", null: false
    t.string "author_type", null: false
    t.bigint "author_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "hold_on_reply", default: false, null: false
    t.index ["account_id", "status"], name: "idx_recurring_sched_msgs_on_account_status"
    t.index ["account_id"], name: "index_recurring_scheduled_messages_on_account_id"
    t.index ["author_type", "author_id"], name: "index_recurring_scheduled_messages_on_author"
    t.index ["conversation_id", "status"], name: "idx_recurring_sched_msgs_on_conversation_status"
    t.index ["conversation_id"], name: "index_recurring_scheduled_messages_on_conversation_id"
    t.index ["inbox_id"], name: "index_recurring_scheduled_messages_on_inbox_id"
    t.index ["status"], name: "idx_recurring_sched_msgs_on_status"
  end

  create_table "related_categories", force: :cascade do |t|
    t.bigint "category_id"
    t.bigint "related_category_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["category_id", "related_category_id"], name: "index_related_categories_on_category_id_and_related_category_id", unique: true
    t.index ["related_category_id", "category_id"], name: "index_related_categories_on_related_category_id_and_category_id", unique: true
  end

  create_table "reporting_events", force: :cascade do |t|
    t.string "name"
    t.float "value"
    t.integer "account_id"
    t.integer "inbox_id"
    t.integer "user_id"
    t.integer "conversation_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.float "value_in_business_hours"
    t.datetime "event_start_time", precision: nil
    t.datetime "event_end_time", precision: nil
    t.index ["account_id", "name", "created_at"], name: "reporting_events__account_id__name__created_at"
    t.index ["account_id", "name", "inbox_id", "created_at"], name: "index_reporting_events_for_response_distribution"
    t.index ["account_id"], name: "index_reporting_events_on_account_id"
    t.index ["conversation_id"], name: "index_reporting_events_on_conversation_id"
    t.index ["created_at"], name: "index_reporting_events_on_created_at"
    t.index ["inbox_id"], name: "index_reporting_events_on_inbox_id"
    t.index ["name"], name: "index_reporting_events_on_name"
    t.index ["user_id"], name: "index_reporting_events_on_user_id"
  end

  create_table "reporting_events_rollups", force: :cascade do |t|
    t.integer "account_id", null: false
    t.date "date", null: false
    t.string "dimension_type", null: false
    t.bigint "dimension_id", null: false
    t.string "metric", null: false
    t.bigint "count", default: 0, null: false
    t.float "sum_value", default: 0.0, null: false
    t.float "sum_value_business_hours", default: 0.0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "date", "dimension_type", "dimension_id", "metric"], name: "index_rollup_unique_key", unique: true
    t.index ["account_id", "dimension_type", "date"], name: "index_rollup_summary"
    t.index ["account_id", "metric", "date"], name: "index_rollup_timeseries"
  end

  create_table "sales_asaas_installment_payments", force: :cascade do |t|
    t.bigint "sales_quote_id", null: false
    t.string "asaas_payment_id", null: false
    t.string "asaas_installment_id", null: false
    t.integer "installment_number"
    t.integer "amount_cents", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.date "due_date"
    t.datetime "paid_at"
    t.jsonb "payload", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["asaas_installment_id"], name: "index_sales_asaas_installment_payments_on_asaas_installment_id"
    t.index ["asaas_payment_id"], name: "index_sales_asaas_installment_payments_on_asaas_payment_id", unique: true
    t.index ["sales_quote_id"], name: "index_sales_asaas_installment_payments_on_sales_quote_id"
  end

  create_table "sales_contract_templates", force: :cascade do |t|
    t.integer "version", null: false
    t.text "content", null: false
    t.string "created_by_name"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "requires_resign_on_renewal", default: false, null: false
    t.index ["version"], name: "index_sales_contract_templates_on_version", unique: true
  end

  create_table "sales_contracts", force: :cascade do |t|
    t.bigint "sales_quote_id"
    t.bigint "sales_contract_template_id", null: false
    t.integer "status", default: 0, null: false
    t.string "person_type", null: false
    t.jsonb "data", default: {}, null: false
    t.string "payment_method", null: false
    t.integer "installments"
    t.string "autentique_document_id"
    t.string "signing_url"
    t.boolean "sandbox", default: false, null: false
    t.text "error_message"
    t.datetime "auris_signed_at"
    t.datetime "signed_at"
    t.datetime "cancelled_at"
    t.datetime "deadline_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "account_id"
    t.bigint "license_renewal_id"
    t.index ["account_id"], name: "index_sales_contracts_on_account_id"
    t.index ["autentique_document_id"], name: "index_sales_contracts_on_autentique_document_id", unique: true
    t.index ["license_renewal_id"], name: "index_sales_contracts_on_license_renewal_id"
    t.index ["sales_contract_template_id"], name: "index_sales_contracts_on_sales_contract_template_id"
    t.index ["sales_quote_id"], name: "index_sales_contracts_on_sales_quote_id"
  end

  create_table "sales_discounts", force: :cascade do |t|
    t.string "name", null: false
    t.decimal "percent", precision: 5, scale: 2
    t.string "stripe_product_ids", default: [], null: false, array: true
    t.boolean "expires_with_reservation", default: false, null: false
    t.boolean "active", default: true, null: false
    t.integer "position", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "kind", default: "percent", null: false
    t.integer "amount_cents"
  end

  create_table "sales_quote_events", force: :cascade do |t|
    t.bigint "sales_quote_id", null: false
    t.bigint "user_id"
    t.string "event", null: false
    t.jsonb "metadata", default: {}, null: false
    t.datetime "created_at", null: false
    t.index ["sales_quote_id", "created_at"], name: "index_sales_quote_events_on_sales_quote_id_and_created_at"
    t.index ["sales_quote_id"], name: "index_sales_quote_events_on_sales_quote_id"
    t.index ["user_id"], name: "index_sales_quote_events_on_user_id"
  end

  create_table "sales_quote_items", force: :cascade do |t|
    t.bigint "sales_quote_id", null: false
    t.string "stripe_price_id", null: false
    t.string "stripe_product_id"
    t.string "name", null: false
    t.integer "unit_amount", null: false
    t.integer "quantity", default: 1, null: false
    t.string "recurring_interval"
    t.integer "kind", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["sales_quote_id"], name: "index_sales_quote_items_on_sales_quote_id"
  end

  create_table "sales_quotes", force: :cascade do |t|
    t.string "public_token", null: false
    t.string "access_code", null: false
    t.string "verification_phone_last4"
    t.bigint "seller_id", null: false
    t.bigint "account_id"
    t.string "clickup_task_id", null: false
    t.string "clickup_status"
    t.datetime "clickup_status_synced_at"
    t.integer "status", default: 0, null: false
    t.datetime "reserved_until"
    t.string "prospect_name"
    t.string "prospect_email"
    t.string "prospect_phone"
    t.string "prospect_document"
    t.string "company_name"
    t.string "company_document"
    t.boolean "meeting_discount", default: false, null: false
    t.string "coupon_id"
    t.integer "payment_method"
    t.integer "billing_cycle"
    t.integer "subtotal_amount", default: 0, null: false
    t.integer "discount_amount", default: 0, null: false
    t.integer "total_amount", default: 0, null: false
    t.string "currency", default: "brl", null: false
    t.string "discount_summary"
    t.string "stripe_customer_id"
    t.string "stripe_subscription_id"
    t.string "stripe_invoice_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "token_payment_method_id"
    t.string "billing_name"
    t.string "asaas_payment_link_id"
    t.string "asaas_payment_link_url"
    t.datetime "token_card_waived_at"
    t.boolean "api_integration_waived", default: false, null: false
    t.string "asaas_customer_id"
    t.string "asaas_installment_id"
    t.string "asaas_invoice_url"
    t.string "inter_txid"
    t.text "inter_pix_payload"
    t.integer "meeting_discount_amount", default: 0, null: false
    t.datetime "boleto_enabled_at"
    t.integer "waivers_amount", default: 0, null: false
    t.jsonb "applied_discounts", default: [], null: false
    t.string "fbclid"
    t.datetime "fbclid_captured_at"
    t.string "client_ip"
    t.string "client_user_agent"
    t.datetime "card_recurring_enabled_at"
    t.index ["account_id"], name: "index_sales_quotes_on_account_id"
    t.index ["clickup_task_id"], name: "index_sales_quotes_on_clickup_task_id"
    t.index ["inter_txid"], name: "index_sales_quotes_on_inter_txid", unique: true, where: "(inter_txid IS NOT NULL)"
    t.index ["public_token"], name: "index_sales_quotes_on_public_token", unique: true
    t.index ["seller_id"], name: "index_sales_quotes_on_seller_id"
    t.index ["status"], name: "index_sales_quotes_on_status"
  end

  create_table "schedule_blocks", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "clinic_unit_id", null: false
    t.bigint "professional_id"
    t.datetime "starts_at", null: false
    t.datetime "ends_at", null: false
    t.string "reason"
    t.bigint "created_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "starts_at"], name: "index_schedule_blocks_on_account_id_and_starts_at"
    t.index ["clinic_unit_id"], name: "index_schedule_blocks_on_clinic_unit_id"
    t.index ["created_by_id"], name: "index_schedule_blocks_on_created_by_id"
    t.index ["professional_id"], name: "index_schedule_blocks_on_professional_id"
  end

  create_table "scheduled_messages", force: :cascade do |t|
    t.text "content"
    t.jsonb "template_params", default: {}
    t.datetime "scheduled_at"
    t.integer "status", default: 0, null: false
    t.bigint "account_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "inbox_id", null: false
    t.string "author_type"
    t.bigint "author_id"
    t.bigint "message_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "recurring_scheduled_message_id"
    t.boolean "hold_on_reply", default: false, null: false
    t.string "failure_reason"
    t.boolean "marketing", default: false, null: false
    t.string "watched_stage_type"
    t.bigint "watched_stage_id"
    t.boolean "advance_on_send", default: false, null: false
    t.index ["account_id", "status"], name: "index_scheduled_messages_on_account_id_and_status"
    t.index ["account_id"], name: "index_scheduled_messages_on_account_id"
    t.index ["author_type", "author_id", "status"], name: "idx_on_author_type_author_id_status_6997d67ef6"
    t.index ["author_type", "author_id"], name: "index_scheduled_messages_on_author"
    t.index ["conversation_id", "scheduled_at"], name: "index_scheduled_messages_on_conversation_id_and_scheduled_at"
    t.index ["conversation_id", "status"], name: "index_scheduled_messages_on_conversation_id_and_status"
    t.index ["conversation_id"], name: "index_scheduled_messages_on_conversation_id"
    t.index ["inbox_id", "status"], name: "index_scheduled_messages_on_inbox_id_and_status"
    t.index ["inbox_id"], name: "index_scheduled_messages_on_inbox_id"
    t.index ["message_id"], name: "index_scheduled_messages_on_message_id"
    t.index ["recurring_scheduled_message_id"], name: "index_scheduled_messages_on_recurring_scheduled_message_id"
    t.index ["status", "scheduled_at"], name: "index_scheduled_messages_on_status_and_scheduled_at"
  end

  create_table "secretary_confirmation_send_logs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.text "calendar_id", default: "", null: false
    t.text "event_id", null: false
    t.string "reminder_type", null: false
    t.datetime "sent_at", default: -> { "CURRENT_TIMESTAMP" }, null: false
    t.index ["account_id", "event_id", "calendar_id", "reminder_type"], name: "index_secretary_confirmation_send_logs_uniqueness", unique: true
  end

  create_table "secretary_confirmations", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "versao_workflow"
    t.text "calendar_id"
    t.string "inbox_id"
    t.integer "unidade_id"
    t.text "message"
    t.text "message_96h"
    t.text "message_72h"
    t.text "message_48h"
    t.text "message_hj"
    t.text "message_2h"
    t.text "message_30m"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_secretary_confirmations_on_account_id"
    t.index ["versao_workflow"], name: "index_secretary_confirmations_on_versao_workflow"
  end

  create_table "secretary_prompts", force: :cascade do |t|
    t.text "core_behavior"
    t.text "communication_rules"
    t.text "medical_compliance"
    t.text "tools_usage"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
  end

  create_table "secretary_resource_types", force: :cascade do |t|
    t.string "description", null: false
  end

  create_table "secretary_resources", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "secretary_resource_type_id", null: false
    t.string "key", null: false
    t.string "idioma"
    t.text "resource_url"
    t.text "caption"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "key", "idioma"], name: "index_secretary_resources_on_account_id_and_key_and_idioma"
    t.index ["secretary_resource_type_id"], name: "index_secretary_resources_on_secretary_resource_type_id"
  end

  create_table "secretary_special_scenarios", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.text "situacao"
    t.text "gatilho"
    t.text "instrucao"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index "account_id, lower((name)::text)", name: "index_secretary_special_scenarios_on_account_id_and_lower_name", unique: true
  end

  create_table "secretary_versions", force: :cascade do |t|
    t.string "name", null: false
    t.datetime "released_at"
    t.string "webhook_url", null: false
    t.string "workflow_id"
    t.integer "status", default: 0, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "secret"
    t.index ["name"], name: "index_secretary_versions_on_name", unique: true
    t.index ["webhook_url"], name: "index_secretary_versions_on_webhook_url", unique: true
  end

  create_table "sla_events", force: :cascade do |t|
    t.bigint "applied_sla_id", null: false
    t.bigint "conversation_id", null: false
    t.bigint "account_id", null: false
    t.bigint "sla_policy_id", null: false
    t.bigint "inbox_id", null: false
    t.integer "event_type"
    t.jsonb "meta", default: {}
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_sla_events_on_account_id"
    t.index ["applied_sla_id"], name: "index_sla_events_on_applied_sla_id"
    t.index ["conversation_id"], name: "index_sla_events_on_conversation_id"
    t.index ["inbox_id"], name: "index_sla_events_on_inbox_id"
    t.index ["sla_policy_id"], name: "index_sla_events_on_sla_policy_id"
  end

  create_table "sla_policies", force: :cascade do |t|
    t.string "name", null: false
    t.float "first_response_time_threshold"
    t.float "next_response_time_threshold"
    t.boolean "only_during_business_hours", default: false
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "description"
    t.float "resolution_time_threshold"
    t.index ["account_id"], name: "index_sla_policies_on_account_id"
  end

  create_table "specialties", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "name", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "pending_review", default: false, null: false
    t.index "account_id, lower((name)::text)", name: "index_specialties_on_account_and_lower_name", unique: true
  end

  create_table "taggings", id: :serial, force: :cascade do |t|
    t.integer "tag_id"
    t.string "taggable_type"
    t.integer "taggable_id"
    t.string "tagger_type"
    t.integer "tagger_id"
    t.string "context", limit: 128
    t.datetime "created_at", precision: nil
    t.index ["context"], name: "index_taggings_on_context"
    t.index ["tag_id", "taggable_id", "taggable_type", "context", "tagger_id", "tagger_type"], name: "taggings_idx", unique: true
    t.index ["tag_id"], name: "index_taggings_on_tag_id"
    t.index ["taggable_id", "taggable_type", "context"], name: "index_taggings_on_taggable_id_and_taggable_type_and_context"
    t.index ["taggable_id", "taggable_type", "tagger_id", "context"], name: "taggings_idy"
    t.index ["taggable_id"], name: "index_taggings_on_taggable_id"
    t.index ["taggable_type"], name: "index_taggings_on_taggable_type"
    t.index ["tagger_id", "tagger_type"], name: "index_taggings_on_tagger_id_and_tagger_type"
    t.index ["tagger_id"], name: "index_taggings_on_tagger_id"
  end

  create_table "tags", id: :serial, force: :cascade do |t|
    t.string "name"
    t.integer "taggings_count", default: 0
    t.index "lower((name)::text) gin_trgm_ops", name: "tags_name_trgm_idx", using: :gin
    t.index ["name"], name: "index_tags_on_name", unique: true
  end

  create_table "team_members", force: :cascade do |t|
    t.bigint "team_id", null: false
    t.bigint "user_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["team_id", "user_id"], name: "index_team_members_on_team_id_and_user_id", unique: true
    t.index ["team_id"], name: "index_team_members_on_team_id"
    t.index ["user_id"], name: "index_team_members_on_user_id"
  end

  create_table "teams", force: :cascade do |t|
    t.string "name", null: false
    t.text "description"
    t.boolean "allow_auto_assign", default: true
    t.bigint "account_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "auto_assign_include_offline", default: false, null: false
    t.index ["account_id"], name: "index_teams_on_account_id"
    t.index ["name", "account_id"], name: "index_teams_on_name_and_account_id", unique: true
  end

  create_table "terms_acceptance_requests", force: :cascade do |t|
    t.bigint "terms_version_id", null: false
    t.bigint "created_by_id", null: false
    t.integer "kind", default: 1, null: false
    t.integer "status", default: 0, null: false
    t.date "document_date", null: false
    t.datetime "deadline_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["created_by_id"], name: "index_terms_acceptance_requests_on_created_by_id"
    t.index ["deadline_at"], name: "index_terms_acceptance_requests_on_deadline_at"
    t.index ["status"], name: "index_terms_acceptance_requests_on_status"
    t.index ["terms_version_id"], name: "index_terms_acceptance_requests_on_terms_version_id"
  end

  create_table "terms_acceptances", force: :cascade do |t|
    t.bigint "terms_version_id", null: false
    t.bigint "sales_quote_id"
    t.bigint "account_id"
    t.integer "status", default: 0, null: false
    t.string "request_token"
    t.datetime "requested_at"
    t.string "signer_name"
    t.string "signer_email"
    t.string "signer_document"
    t.datetime "signed_at"
    t.string "ip_address"
    t.string "user_agent"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "terms_acceptance_request_id"
    t.bigint "account_user_id"
    t.integer "kind", default: 0, null: false
    t.datetime "deadline_at"
    t.boolean "required", default: false, null: false
    t.index ["account_id"], name: "index_terms_acceptances_on_account_id"
    t.index ["account_user_id"], name: "index_terms_acceptances_on_account_user_id"
    t.index ["deadline_at"], name: "index_terms_acceptances_on_deadline_at"
    t.index ["kind"], name: "index_terms_acceptances_on_kind"
    t.index ["request_token"], name: "index_terms_acceptances_on_request_token", unique: true
    t.index ["sales_quote_id"], name: "index_terms_acceptances_on_sales_quote_id"
    t.index ["status"], name: "index_terms_acceptances_on_status"
    t.index ["terms_acceptance_request_id"], name: "index_terms_acceptances_on_terms_acceptance_request_id"
    t.index ["terms_version_id"], name: "index_terms_acceptances_on_terms_version_id"
  end

  create_table "terms_versions", force: :cascade do |t|
    t.string "source_url", null: false
    t.text "content", null: false
    t.string "content_hash", null: false
    t.datetime "fetched_at", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.date "document_date"
    t.index ["content_hash"], name: "index_terms_versions_on_content_hash"
  end

  create_table "ticket_updates", force: :cascade do |t|
    t.bigint "ticket_id", null: false
    t.bigint "user_id"
    t.string "actor_name", null: false
    t.text "body", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["ticket_id"], name: "index_ticket_updates_on_ticket_id"
    t.index ["user_id"], name: "index_ticket_updates_on_user_id"
  end

  create_table "tickets", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "context_type", null: false
    t.bigint "context_id", null: false
    t.bigint "conversation_id"
    t.string "clickup_task_id"
    t.string "clickup_task_url"
    t.string "clickup_status_id"
    t.string "clickup_status_name"
    t.integer "sync_status", default: 0, null: false
    t.integer "sync_attempts", default: 0, null: false
    t.text "sync_error"
    t.text "relatar_problema", null: false
    t.text "comportamento_esperado"
    t.text "resposta_para_cliente"
    t.datetime "resposta_notified_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "approval_status", default: 0, null: false
    t.bigint "approved_by_id"
    t.datetime "approval_decided_at"
    t.text "rejection_reason"
    t.text "original_problem"
    t.text "original_expected"
    t.index ["account_id", "approval_status"], name: "index_tickets_on_account_id_and_approval_status"
    t.index ["account_id", "created_at"], name: "index_tickets_on_account_id_and_created_at"
    t.index ["account_id", "user_id", "created_at"], name: "index_tickets_on_account_id_and_user_id_and_created_at"
    t.index ["account_id"], name: "index_tickets_on_account_id"
    t.index ["approved_by_id"], name: "index_tickets_on_approved_by_id"
    t.index ["clickup_task_id"], name: "index_tickets_on_clickup_task_id", unique: true, where: "(clickup_task_id IS NOT NULL)"
    t.index ["context_type", "context_id"], name: "index_tickets_on_context_type_and_context_id"
    t.index ["conversation_id"], name: "index_tickets_on_conversation_id"
    t.index ["user_id"], name: "index_tickets_on_user_id"
  end

  create_table "token_invoices", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "stripe_invoice_id", null: false
    t.string "period", null: false
    t.integer "amount", default: 0, null: false
    t.jsonb "items", default: [], null: false
    t.date "due_on", null: false
    t.integer "status", default: 0, null: false
    t.string "hosted_invoice_url"
    t.string "asaas_payment_id"
    t.string "boleto_url"
    t.datetime "charge_attempted_at"
    t.datetime "issued_notice_at"
    t.datetime "overdue_notice_at"
    t.datetime "ai_off_at"
    t.datetime "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_token_invoices_on_account_id"
    t.index ["asaas_payment_id"], name: "index_token_invoices_on_asaas_payment_id", where: "(asaas_payment_id IS NOT NULL)"
    t.index ["status"], name: "index_token_invoices_on_status"
    t.index ["stripe_invoice_id"], name: "index_token_invoices_on_stripe_invoice_id", unique: true
  end

  create_table "tracked_link_clicks", force: :cascade do |t|
    t.bigint "tracked_link_id", null: false
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "conversation_id"
    t.jsonb "params", default: {}, null: false
    t.string "user_agent"
    t.string "ip_hash"
    t.datetime "created_at", null: false
    t.index ["inbox_id", "created_at"], name: "index_tracked_link_clicks_on_inbox_id_and_created_at"
    t.index ["tracked_link_id"], name: "index_tracked_link_clicks_on_tracked_link_id"
  end

  create_table "tracked_links", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "inbox_id", null: false
    t.bigint "created_by_id"
    t.string "name", null: false
    t.string "origem", null: false
    t.string "campaign_name"
    t.text "message_text", null: false
    t.string "slug", null: false
    t.string "code", null: false
    t.boolean "active", default: true, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "code"], name: "index_tracked_links_on_account_id_and_code", unique: true
    t.index ["inbox_id"], name: "index_tracked_links_on_inbox_id"
    t.index ["slug"], name: "index_tracked_links_on_slug", unique: true
  end

  create_table "upgrade_orders", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "kind", null: false
    t.jsonb "items", default: [], null: false
    t.integer "months_remaining"
    t.integer "amount", null: false
    t.decimal "pix_discount_percent", precision: 5, scale: 2, default: "0.0", null: false
    t.integer "charge_amount", null: false
    t.string "payment_method", null: false
    t.integer "installments", default: 1, null: false
    t.string "status", default: "pending", null: false
    t.string "inter_txid"
    t.text "inter_pix_payload"
    t.string "asaas_installment_id"
    t.string "asaas_invoice_url"
    t.string "stripe_invoice_id"
    t.string "clickup_task_id"
    t.datetime "paid_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "commercial_offer_id"
    t.index ["account_id"], name: "index_upgrade_orders_on_account_id"
    t.index ["asaas_installment_id"], name: "index_upgrade_orders_on_asaas_installment_id"
    t.index ["commercial_offer_id"], name: "index_upgrade_orders_on_commercial_offer_id"
    t.index ["inter_txid"], name: "index_upgrade_orders_on_inter_txid", unique: true, where: "(inter_txid IS NOT NULL)"
    t.index ["status", "created_at"], name: "index_upgrade_orders_on_status_and_created_at"
    t.index ["user_id"], name: "index_upgrade_orders_on_user_id"
  end

  create_table "user_sessions", force: :cascade do |t|
    t.bigint "user_id", null: false
    t.string "client_id", null: false
    t.string "ip_address"
    t.string "user_agent"
    t.string "browser_name"
    t.string "browser_version"
    t.string "device_name"
    t.string "platform_name"
    t.string "platform_version"
    t.string "city"
    t.string "country"
    t.string "country_code"
    t.datetime "last_activity_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["user_id", "client_id"], name: "index_user_sessions_on_user_id_and_client_id", unique: true
    t.index ["user_id"], name: "index_user_sessions_on_user_id"
  end

  create_table "users", id: :serial, force: :cascade do |t|
    t.string "provider", default: "email", null: false
    t.string "uid", default: "", null: false
    t.string "encrypted_password", default: "", null: false
    t.string "reset_password_token"
    t.datetime "reset_password_sent_at", precision: nil
    t.datetime "remember_created_at", precision: nil
    t.integer "sign_in_count", default: 0, null: false
    t.datetime "current_sign_in_at", precision: nil
    t.datetime "last_sign_in_at", precision: nil
    t.string "current_sign_in_ip"
    t.string "last_sign_in_ip"
    t.string "confirmation_token"
    t.datetime "confirmed_at", precision: nil
    t.datetime "confirmation_sent_at", precision: nil
    t.string "unconfirmed_email"
    t.string "name", null: false
    t.string "display_name"
    t.string "email"
    t.json "tokens"
    t.datetime "created_at", precision: nil, null: false
    t.datetime "updated_at", precision: nil, null: false
    t.string "pubsub_token"
    t.integer "availability", default: 0
    t.jsonb "ui_settings", default: {}
    t.jsonb "custom_attributes", default: {}
    t.string "type"
    t.text "message_signature"
    t.string "otp_secret"
    t.integer "consumed_timestep"
    t.boolean "otp_required_for_login", default: false, null: false
    t.text "otp_backup_codes"
    t.string "last_seen_release_tag"
    t.string "super_admin_role"
    t.datetime "mfa_required_since"
    t.index "f_unaccent((name)::text) gin_trgm_ops", name: "idx_users_name_unaccent_trgm", using: :gin
    t.index ["email"], name: "index_users_on_email"
    t.index ["otp_required_for_login"], name: "index_users_on_otp_required_for_login"
    t.index ["otp_secret"], name: "index_users_on_otp_secret", unique: true
    t.index ["pubsub_token"], name: "index_users_on_pubsub_token", unique: true
    t.index ["reset_password_token"], name: "index_users_on_reset_password_token", unique: true
    t.index ["uid", "provider"], name: "index_users_on_uid_and_provider", unique: true
  end

  create_table "virtual_clinic_agent_skills", force: :cascade do |t|
    t.bigint "agent_id", null: false
    t.bigint "skill_id", null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["agent_id", "skill_id"], name: "index_virtual_clinic_agent_skills_on_agent_id_and_skill_id", unique: true
    t.index ["agent_id"], name: "index_virtual_clinic_agent_skills_on_agent_id"
    t.index ["skill_id"], name: "index_virtual_clinic_agent_skills_on_skill_id"
  end

  create_table "virtual_clinic_agents", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "key", null: false
    t.string "name", null: false
    t.string "role"
    t.text "scope"
    t.text "instructions"
    t.integer "origin", default: 0, null: false
    t.boolean "enabled", default: true, null: false
    t.string "template"
    t.string "model"
    t.jsonb "delegates_to", default: [], null: false
    t.jsonb "suggestions", default: [], null: false
    t.jsonb "who_can_talk", default: [], null: false
    t.jsonb "avatar", default: {}, null: false
    t.jsonb "desk", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.string "title", limit: 40
    t.index ["account_id", "key"], name: "index_virtual_clinic_agents_on_account_id_and_key", unique: true
    t.index ["account_id"], name: "index_virtual_clinic_agents_on_account_id"
  end

  create_table "virtual_clinic_alerts", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.integer "persona", null: false
    t.string "rule", null: false
    t.jsonb "payload", default: {}, null: false
    t.datetime "acknowledged_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "user_id"
    t.index ["account_id", "rule", "created_at"], name: "idx_on_account_id_rule_created_at_3e13cf67c1"
    t.index ["user_id"], name: "index_virtual_clinic_alerts_on_user_id"
  end

  create_table "virtual_clinic_audit_logs", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id"
    t.string "agent_key"
    t.string "action", null: false
    t.string "subject_type"
    t.bigint "subject_id"
    t.jsonb "details", default: {}, null: false
    t.boolean "refused", default: false, null: false
    t.datetime "created_at", null: false
    t.index ["account_id", "created_at"], name: "index_virtual_clinic_audit_logs_on_account_id_and_created_at"
    t.index ["user_id"], name: "index_virtual_clinic_audit_logs_on_user_id"
  end

  create_table "virtual_clinic_layouts", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "updated_by_id"
    t.jsonb "layout", default: {}, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_virtual_clinic_layouts_on_account_id", unique: true
    t.index ["updated_by_id"], name: "index_virtual_clinic_layouts_on_updated_by_id"
  end

  create_table "virtual_clinic_memories", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "agent_key"
    t.integer "scope", default: 0, null: false
    t.bigint "user_id"
    t.text "text", null: false
    t.integer "origin", default: 0, null: false
    t.bigint "created_by_id"
    t.datetime "deleted_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "deleted_at"], name: "index_virtual_clinic_memories_on_account_id_and_deleted_at"
    t.index ["created_by_id"], name: "index_virtual_clinic_memories_on_created_by_id"
    t.index ["user_id"], name: "index_virtual_clinic_memories_on_user_id"
  end

  create_table "virtual_clinic_messages", force: :cascade do |t|
    t.bigint "thread_id", null: false
    t.integer "role", null: false
    t.integer "status", default: 0, null: false
    t.text "content"
    t.jsonb "tool_calls", default: [], null: false
    t.string "model"
    t.integer "input_tokens"
    t.integer "output_tokens"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.jsonb "attachments", default: [], null: false
    t.integer "cached_tokens"
    t.integer "llm_calls"
    t.decimal "cost_usd", precision: 12, scale: 6
    t.bigint "run_id"
    t.index ["content"], name: "index_virtual_clinic_messages_on_content_trgm", opclass: :gin_trgm_ops, using: :gin
    t.index ["run_id"], name: "index_virtual_clinic_messages_on_run_id"
    t.index ["thread_id"], name: "index_virtual_clinic_messages_on_thread_id"
  end

  create_table "virtual_clinic_pending_actions", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.bigint "message_id"
    t.bigint "run_id"
    t.string "agent_key", null: false
    t.string "action_key", null: false
    t.jsonb "params", default: {}, null: false
    t.jsonb "original_params", default: {}, null: false
    t.text "reason"
    t.integer "status", default: 0, null: false
    t.string "token_digest", null: false
    t.bigint "decided_by_id"
    t.datetime "decided_at"
    t.text "error"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "user_id", "status"], name: "idx_on_account_id_user_id_status_ed0da026f3"
    t.index ["account_id"], name: "index_virtual_clinic_pending_actions_on_account_id"
    t.index ["decided_by_id"], name: "index_virtual_clinic_pending_actions_on_decided_by_id"
    t.index ["message_id"], name: "index_virtual_clinic_pending_actions_on_message_id"
    t.index ["run_id"], name: "index_virtual_clinic_pending_actions_on_run_id"
    t.index ["user_id"], name: "index_virtual_clinic_pending_actions_on_user_id"
  end

  create_table "virtual_clinic_pins", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.string "agent_key", null: false
    t.string "title", null: false
    t.string "chart_type", null: false
    t.jsonb "series_names", default: [], null: false
    t.jsonb "queries", default: [], null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_virtual_clinic_pins_on_account_id"
    t.index ["user_id"], name: "index_virtual_clinic_pins_on_user_id"
  end

  create_table "virtual_clinic_routine_runs", force: :cascade do |t|
    t.bigint "routine_id"
    t.bigint "account_id", null: false
    t.string "agent_key", null: false
    t.bigint "user_id"
    t.integer "kind", default: 0, null: false
    t.integer "status", default: 0, null: false
    t.decimal "cost_usd", precision: 12, scale: 6
    t.text "prompt"
    t.text "result"
    t.bigint "thread_id"
    t.bigint "message_id"
    t.string "requested_by_agent"
    t.jsonb "details", default: {}, null: false
    t.datetime "started_at"
    t.datetime "finished_at"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "kind", "created_at"], name: "idx_on_account_id_kind_created_at_2130a2b6df"
    t.index ["account_id"], name: "index_virtual_clinic_routine_runs_on_account_id"
    t.index ["routine_id"], name: "index_virtual_clinic_routine_runs_on_routine_id"
    t.index ["user_id"], name: "index_virtual_clinic_routine_runs_on_user_id"
  end

  create_table "virtual_clinic_routines", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.string "agent_key", null: false
    t.bigint "owner_id", null: false
    t.text "prompt", null: false
    t.integer "trigger_type", default: 0, null: false
    t.jsonb "schedule", default: {}, null: false
    t.string "timezone"
    t.string "event_key"
    t.datetime "next_run_at"
    t.datetime "last_run_at"
    t.integer "status", default: 0, null: false
    t.integer "consecutive_failures", default: 0, null: false
    t.boolean "silent", default: false, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id"], name: "index_virtual_clinic_routines_on_account_id"
    t.index ["owner_id"], name: "index_virtual_clinic_routines_on_owner_id"
    t.index ["status", "next_run_at"], name: "index_virtual_clinic_routines_on_status_and_next_run_at"
  end

  create_table "virtual_clinic_skills", force: :cascade do |t|
    t.bigint "account_id"
    t.integer "origin", default: 0, null: false
    t.string "key", null: false
    t.string "name", null: false
    t.text "instructions"
    t.jsonb "tool_keys", default: [], null: false
    t.integer "version", default: 1, null: false
    t.bigint "created_by_id"
    t.bigint "updated_by_id"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.index ["account_id", "key"], name: "index_virtual_clinic_skills_on_account_id_and_key", unique: true
    t.index ["account_id"], name: "index_virtual_clinic_skills_on_account_id"
    t.index ["created_by_id"], name: "index_virtual_clinic_skills_on_created_by_id"
    t.index ["updated_by_id"], name: "index_virtual_clinic_skills_on_updated_by_id"
  end

  create_table "virtual_clinic_summaries", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.boolean "daily", default: false, null: false
    t.boolean "weekly", default: false, null: false
    t.boolean "monthly", default: false, null: false
    t.integer "hour", default: 8, null: false
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "persona", default: 1, null: false
    t.index ["account_id", "user_id", "persona"], name: "index_virtual_clinic_summaries_on_account_user_persona", unique: true
    t.index ["account_id"], name: "index_virtual_clinic_summaries_on_account_id"
    t.index ["user_id"], name: "index_virtual_clinic_summaries_on_user_id"
  end

  create_table "virtual_clinic_threads", force: :cascade do |t|
    t.bigint "account_id", null: false
    t.bigint "user_id", null: false
    t.integer "persona"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.bigint "parent_message_id"
    t.bigint "agent_id"
    t.datetime "last_read_at"
    t.integer "kind", default: 0, null: false
    t.index ["account_id", "user_id", "persona", "created_at"], name: "index_vc_threads_on_owner_and_persona"
    t.index ["account_id"], name: "index_virtual_clinic_threads_on_account_id"
    t.index ["agent_id"], name: "index_virtual_clinic_threads_on_agent_id"
    t.index ["parent_message_id"], name: "index_virtual_clinic_threads_on_parent_message_id"
    t.index ["user_id"], name: "index_virtual_clinic_threads_on_user_id"
  end

  create_table "webhooks", force: :cascade do |t|
    t.integer "account_id"
    t.integer "inbox_id"
    t.text "url"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.integer "webhook_type", default: 0
    t.jsonb "subscriptions", default: ["conversation_status_changed", "conversation_updated", "conversation_created", "contact_created", "contact_updated", "message_created", "message_updated", "webwidget_triggered"]
    t.string "name"
    t.string "secret"
    t.integer "inbox_ids", default: [], null: false, array: true
    t.index ["account_id", "url"], name: "index_webhooks_on_account_id_and_url", unique: true
  end

  create_table "working_hours", force: :cascade do |t|
    t.bigint "inbox_id"
    t.bigint "account_id"
    t.integer "day_of_week", null: false
    t.boolean "closed_all_day", default: false
    t.integer "open_hour"
    t.integer "open_minutes"
    t.integer "close_hour"
    t.integer "close_minutes"
    t.datetime "created_at", null: false
    t.datetime "updated_at", null: false
    t.boolean "open_all_day", default: false
    t.index ["account_id"], name: "index_working_hours_on_account_id"
    t.index ["inbox_id"], name: "index_working_hours_on_inbox_id"
  end

  add_foreign_key "access_profiles", "accounts"
  add_foreign_key "account_ai_profiles", "accounts", on_delete: :cascade
  add_foreign_key "account_ai_tools", "accounts", on_delete: :cascade
  add_foreign_key "account_ai_tools", "ai_tools"
  add_foreign_key "account_auris_configs", "accounts"
  add_foreign_key "account_auris_configs", "auris_configs"
  add_foreign_key "account_billing_events", "accounts"
  add_foreign_key "account_health_scores", "accounts", on_delete: :cascade
  add_foreign_key "account_integrations", "accounts"
  add_foreign_key "account_integrations", "erp_sources"
  add_foreign_key "account_prompts", "accounts"
  add_foreign_key "account_secretaries", "accounts", on_delete: :cascade
  add_foreign_key "account_secretaries", "ai_models"
  add_foreign_key "account_secretaries", "secretary_versions"
  add_foreign_key "account_secretaries", "secretary_versions", column: "simulator_version_id"
  add_foreign_key "account_subscription_items", "account_subscriptions"
  add_foreign_key "account_subscriptions", "accounts"
  add_foreign_key "account_subscriptions", "sales_quotes", on_delete: :nullify
  add_foreign_key "account_users", "access_profiles", on_delete: :nullify
  add_foreign_key "accounts", "erp_sources"
  add_foreign_key "accounts", "users", column: "mcp_enabled_by_id", on_delete: :nullify
  add_foreign_key "active_storage_attachments", "active_storage_blobs", column: "blob_id"
  add_foreign_key "active_storage_variant_records", "active_storage_blobs", column: "blob_id"
  add_foreign_key "ai_assignment_attempts", "conversations", on_delete: :cascade
  add_foreign_key "ai_models", "ai_providers"
  add_foreign_key "appointment_procedures", "accounts", on_delete: :cascade
  add_foreign_key "appointment_procedures", "appointments", on_delete: :cascade
  add_foreign_key "appointment_procedures", "clinic_insurance_plans", on_delete: :nullify
  add_foreign_key "appointment_procedures", "clinic_insurers", on_delete: :nullify
  add_foreign_key "appointment_procedures", "clinic_private_payment_methods", on_delete: :nullify
  add_foreign_key "appointment_procedures", "clinic_procedures", on_delete: :nullify
  add_foreign_key "appointments", "accounts", on_delete: :cascade
  add_foreign_key "appointments", "clinic_units", on_delete: :nullify
  add_foreign_key "appointments", "contacts", on_delete: :cascade
  add_foreign_key "appointments", "conversations", on_delete: :cascade
  add_foreign_key "appointments", "erp_sources"
  add_foreign_key "appointments", "professionals", on_delete: :nullify
  add_foreign_key "campaign_spends", "accounts"
  add_foreign_key "campaigns", "campaigns", column: "parent_campaign_id", on_delete: :cascade
  add_foreign_key "canned_responses", "inboxes"
  add_foreign_key "clinic_insurance_plans", "clinic_insurers", on_delete: :cascade
  add_foreign_key "clinic_insurer_procedure_exclusions", "clinic_insurers", on_delete: :cascade
  add_foreign_key "clinic_insurer_procedure_exclusions", "clinic_procedures", on_delete: :cascade
  add_foreign_key "clinic_insurers", "clinic_units", on_delete: :cascade
  add_foreign_key "clinic_price_tables", "clinic_units", on_delete: :cascade
  add_foreign_key "clinic_private_payment_methods", "clinic_units", on_delete: :cascade
  add_foreign_key "clinic_procedure_categories", "clinic_units", on_delete: :cascade
  add_foreign_key "clinic_procedure_categories", "procedure_category_kinds"
  add_foreign_key "clinic_procedure_coverages", "clinic_insurance_plans", on_delete: :cascade
  add_foreign_key "clinic_procedure_coverages", "clinic_insurers", on_delete: :cascade
  add_foreign_key "clinic_procedure_coverages", "clinic_procedures", on_delete: :cascade
  add_foreign_key "clinic_procedure_prices", "clinic_price_tables", on_delete: :cascade
  add_foreign_key "clinic_procedure_prices", "clinic_procedures", on_delete: :cascade
  add_foreign_key "clinic_procedures", "clinic_procedure_categories"
  add_foreign_key "clinic_procedures", "clinic_units", on_delete: :cascade
  add_foreign_key "clinic_search_entries", "accounts", on_delete: :cascade
  add_foreign_key "clinic_search_entries", "clinic_units", on_delete: :cascade
  add_foreign_key "clinic_unit_business_hours", "clinic_units", on_delete: :cascade
  add_foreign_key "clinic_unit_differentials", "clinic_units", on_delete: :cascade
  add_foreign_key "clinic_units", "accounts", on_delete: :cascade
  add_foreign_key "commercial_offers", "accounts"
  add_foreign_key "commercial_offers", "users", column: "created_by_id"
  add_foreign_key "contacts", "languages"
  add_foreign_key "conversations", "funnel_stages", on_delete: :nullify
  add_foreign_key "conversations", "loss_reasons", on_delete: :nullify
  add_foreign_key "conversion_event_dispatches", "accounts"
  add_foreign_key "conversion_event_dispatches", "conversations"
  add_foreign_key "conversion_event_dispatches", "conversion_events"
  add_foreign_key "conversion_event_dispatches", "marketing_pixels", on_delete: :nullify
  add_foreign_key "conversion_events", "accounts"
  add_foreign_key "dashboard_migration_runs", "accounts", on_delete: :cascade
  add_foreign_key "dashboard_migration_runs", "users", column: "super_admin_id", on_delete: :nullify
  add_foreign_key "field_versions", "accounts", on_delete: :cascade
  add_foreign_key "funnel_stage_changes", "accounts", on_delete: :cascade
  add_foreign_key "funnel_stage_changes", "loss_reasons", on_delete: :nullify
  add_foreign_key "funnel_stage_changes", "users", on_delete: :nullify
  add_foreign_key "group_members", "contacts"
  add_foreign_key "group_members", "contacts", column: "group_contact_id"
  add_foreign_key "inbox_ai_off_hours", "inboxes", on_delete: :cascade
  add_foreign_key "inboxes", "portals"
  add_foreign_key "inboxes", "teams", column: "ai_schedule_team_id", on_delete: :nullify
  add_foreign_key "internal_chat_channel_agents", "internal_chat_channels", on_delete: :cascade
  add_foreign_key "internal_chat_channel_agents", "users", column: "added_by_id", on_delete: :nullify
  add_foreign_key "internal_chat_channel_agents", "virtual_clinic_agents", on_delete: :cascade
  add_foreign_key "internal_chat_channel_members", "internal_chat_channels"
  add_foreign_key "internal_chat_channel_members", "users", on_delete: :cascade
  add_foreign_key "internal_chat_channel_teams", "internal_chat_channels"
  add_foreign_key "internal_chat_channel_teams", "teams"
  add_foreign_key "internal_chat_channels", "internal_chat_categories", column: "category_id"
  add_foreign_key "internal_chat_channels", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "internal_chat_drafts", "internal_chat_channels"
  add_foreign_key "internal_chat_drafts", "users", on_delete: :cascade
  add_foreign_key "internal_chat_message_attachments", "internal_chat_messages"
  add_foreign_key "internal_chat_messages", "accounts", on_delete: :cascade
  add_foreign_key "internal_chat_messages", "internal_chat_channels"
  add_foreign_key "internal_chat_messages", "internal_chat_messages", column: "parent_id"
  add_foreign_key "internal_chat_messages", "users", column: "sender_id", on_delete: :nullify
  add_foreign_key "internal_chat_messages", "virtual_clinic_agents", column: "sender_agent_id", on_delete: :nullify
  add_foreign_key "internal_chat_poll_options", "internal_chat_polls"
  add_foreign_key "internal_chat_poll_votes", "internal_chat_poll_options"
  add_foreign_key "internal_chat_poll_votes", "users", on_delete: :cascade
  add_foreign_key "internal_chat_polls", "internal_chat_messages"
  add_foreign_key "internal_chat_reactions", "internal_chat_messages"
  add_foreign_key "internal_chat_reactions", "users", on_delete: :cascade
  add_foreign_key "license_renewals", "accounts"
  add_foreign_key "license_renewals", "sales_quotes"
  add_foreign_key "login_events", "accounts"
  add_foreign_key "login_events", "users"
  add_foreign_key "marketing_ad_accounts", "accounts", on_delete: :cascade
  add_foreign_key "marketing_ad_accounts", "marketing_integrations", on_delete: :cascade
  add_foreign_key "marketing_integrations", "accounts"
  add_foreign_key "marketing_pixels", "accounts"
  add_foreign_key "marketing_pixels", "marketing_integrations", on_delete: :cascade
  add_foreign_key "oauth_access_grants", "oauth_applications", column: "application_id", on_delete: :cascade
  add_foreign_key "oauth_access_grants", "users", column: "resource_owner_id", on_delete: :cascade
  add_foreign_key "oauth_access_tokens", "oauth_applications", column: "application_id", on_delete: :cascade
  add_foreign_key "oauth_access_tokens", "users", column: "resource_owner_id", on_delete: :cascade
  add_foreign_key "operations_notification_acks", "accounts"
  add_foreign_key "operations_notification_acks", "operations_notifications", on_delete: :cascade
  add_foreign_key "operations_notification_acks", "users"
  add_foreign_key "patient_insurances", "clinic_insurance_plans", column: "insurance_plan_id", on_delete: :nullify
  add_foreign_key "patient_insurances", "clinic_insurers", column: "insurer_id"
  add_foreign_key "patient_insurances", "patients", on_delete: :cascade
  add_foreign_key "patients", "accounts", on_delete: :cascade
  add_foreign_key "patients", "contacts", on_delete: :nullify
  add_foreign_key "pipeline_entries", "accounts", on_delete: :cascade
  add_foreign_key "pipeline_entries", "contacts", on_delete: :cascade
  add_foreign_key "pipeline_entries", "loss_reasons", on_delete: :nullify
  add_foreign_key "pipeline_entries", "pipeline_stages"
  add_foreign_key "pipeline_entries", "pipelines", on_delete: :cascade
  add_foreign_key "pipeline_entries", "users", column: "added_by_id", on_delete: :nullify
  add_foreign_key "pipeline_entry_events", "loss_reasons", on_delete: :nullify
  add_foreign_key "pipeline_entry_events", "pipeline_entries", on_delete: :cascade
  add_foreign_key "pipeline_entry_events", "pipeline_stages", column: "from_stage_id", on_delete: :nullify
  add_foreign_key "pipeline_entry_events", "pipeline_stages", column: "to_stage_id", on_delete: :nullify
  add_foreign_key "pipeline_entry_events", "pipelines", on_delete: :cascade
  add_foreign_key "pipeline_entry_events", "users", on_delete: :nullify
  add_foreign_key "pipeline_stages", "pipelines", on_delete: :cascade
  add_foreign_key "pipelines", "accounts", on_delete: :cascade
  add_foreign_key "plan_upgrade_events", "accounts", on_delete: :cascade
  add_foreign_key "plan_upgrade_events", "users", on_delete: :cascade
  add_foreign_key "price_adjustment_items", "accounts", on_delete: :cascade
  add_foreign_key "price_adjustment_items", "price_adjustments", on_delete: :cascade
  add_foreign_key "price_adjustments", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "professional_prices", "clinic_insurance_plans", on_delete: :cascade
  add_foreign_key "professional_prices", "clinic_insurers", on_delete: :cascade
  add_foreign_key "professional_prices", "clinic_price_tables", on_delete: :cascade
  add_foreign_key "professional_prices", "clinic_procedures", on_delete: :cascade
  add_foreign_key "professional_prices", "professional_units", on_delete: :cascade
  add_foreign_key "professional_schedules", "professional_units", on_delete: :cascade
  add_foreign_key "professional_specialties", "professionals", on_delete: :cascade
  add_foreign_key "professional_specialties", "specialties", on_delete: :cascade
  add_foreign_key "professional_unit_insurers", "clinic_insurers", on_delete: :cascade
  add_foreign_key "professional_unit_insurers", "professional_units", on_delete: :cascade
  add_foreign_key "professional_units", "clinic_units", on_delete: :cascade
  add_foreign_key "professional_units", "professionals", on_delete: :cascade
  add_foreign_key "professionals", "accounts", on_delete: :cascade
  add_foreign_key "professionals", "users", on_delete: :nullify
  add_foreign_key "recurring_scheduled_messages", "accounts"
  add_foreign_key "recurring_scheduled_messages", "conversations"
  add_foreign_key "recurring_scheduled_messages", "inboxes"
  add_foreign_key "sales_asaas_installment_payments", "sales_quotes"
  add_foreign_key "sales_contracts", "accounts", on_delete: :nullify
  add_foreign_key "sales_contracts", "license_renewals", on_delete: :nullify
  add_foreign_key "sales_contracts", "sales_contract_templates"
  add_foreign_key "sales_contracts", "sales_quotes", on_delete: :cascade
  add_foreign_key "sales_quote_events", "sales_quotes"
  add_foreign_key "sales_quote_events", "users"
  add_foreign_key "sales_quote_items", "sales_quotes"
  add_foreign_key "sales_quotes", "accounts"
  add_foreign_key "sales_quotes", "users", column: "seller_id"
  add_foreign_key "schedule_blocks", "accounts", on_delete: :cascade
  add_foreign_key "schedule_blocks", "clinic_units", on_delete: :cascade
  add_foreign_key "schedule_blocks", "professionals", on_delete: :cascade
  add_foreign_key "schedule_blocks", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "scheduled_messages", "accounts"
  add_foreign_key "scheduled_messages", "conversations"
  add_foreign_key "scheduled_messages", "inboxes"
  add_foreign_key "scheduled_messages", "messages"
  add_foreign_key "scheduled_messages", "recurring_scheduled_messages"
  add_foreign_key "secretary_confirmation_send_logs", "accounts"
  add_foreign_key "secretary_confirmations", "accounts"
  add_foreign_key "secretary_resources", "accounts"
  add_foreign_key "secretary_resources", "secretary_resource_types"
  add_foreign_key "secretary_special_scenarios", "accounts"
  add_foreign_key "specialties", "accounts", on_delete: :cascade
  add_foreign_key "terms_acceptance_requests", "terms_versions"
  add_foreign_key "terms_acceptance_requests", "users", column: "created_by_id"
  add_foreign_key "terms_acceptances", "account_users"
  add_foreign_key "terms_acceptances", "accounts"
  add_foreign_key "terms_acceptances", "sales_quotes"
  add_foreign_key "terms_acceptances", "terms_acceptance_requests"
  add_foreign_key "terms_acceptances", "terms_versions"
  add_foreign_key "ticket_updates", "tickets", on_delete: :cascade
  add_foreign_key "ticket_updates", "users"
  add_foreign_key "tickets", "accounts", on_delete: :cascade
  add_foreign_key "tickets", "conversations", on_delete: :cascade
  add_foreign_key "tickets", "users", column: "approved_by_id", on_delete: :nullify
  add_foreign_key "tickets", "users", on_delete: :nullify
  add_foreign_key "token_invoices", "accounts"
  add_foreign_key "upgrade_orders", "accounts"
  add_foreign_key "upgrade_orders", "commercial_offers"
  add_foreign_key "upgrade_orders", "users", on_delete: :nullify
  add_foreign_key "user_sessions", "users"
  add_foreign_key "virtual_clinic_agent_skills", "virtual_clinic_agents", column: "agent_id", on_delete: :cascade
  add_foreign_key "virtual_clinic_agent_skills", "virtual_clinic_skills", column: "skill_id", on_delete: :cascade
  add_foreign_key "virtual_clinic_agents", "accounts"
  add_foreign_key "virtual_clinic_alerts", "accounts"
  add_foreign_key "virtual_clinic_alerts", "users", on_delete: :cascade
  add_foreign_key "virtual_clinic_audit_logs", "accounts"
  add_foreign_key "virtual_clinic_audit_logs", "users", on_delete: :nullify
  add_foreign_key "virtual_clinic_layouts", "accounts"
  add_foreign_key "virtual_clinic_layouts", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "virtual_clinic_memories", "accounts"
  add_foreign_key "virtual_clinic_memories", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "virtual_clinic_memories", "users", on_delete: :cascade
  add_foreign_key "virtual_clinic_messages", "virtual_clinic_threads", column: "thread_id"
  add_foreign_key "virtual_clinic_pending_actions", "accounts"
  add_foreign_key "virtual_clinic_pending_actions", "users"
  add_foreign_key "virtual_clinic_pending_actions", "users", column: "decided_by_id", on_delete: :nullify
  add_foreign_key "virtual_clinic_pending_actions", "virtual_clinic_messages", column: "message_id", on_delete: :nullify
  add_foreign_key "virtual_clinic_pending_actions", "virtual_clinic_routine_runs", column: "run_id", on_delete: :nullify
  add_foreign_key "virtual_clinic_pins", "accounts"
  add_foreign_key "virtual_clinic_pins", "users"
  add_foreign_key "virtual_clinic_routine_runs", "accounts"
  add_foreign_key "virtual_clinic_routine_runs", "users", on_delete: :nullify
  add_foreign_key "virtual_clinic_routine_runs", "virtual_clinic_routines", column: "routine_id", on_delete: :nullify
  add_foreign_key "virtual_clinic_routines", "accounts"
  add_foreign_key "virtual_clinic_routines", "users", column: "owner_id", on_delete: :cascade
  add_foreign_key "virtual_clinic_skills", "accounts"
  add_foreign_key "virtual_clinic_skills", "users", column: "created_by_id", on_delete: :nullify
  add_foreign_key "virtual_clinic_skills", "users", column: "updated_by_id", on_delete: :nullify
  add_foreign_key "virtual_clinic_summaries", "accounts"
  add_foreign_key "virtual_clinic_summaries", "users", on_delete: :cascade
  add_foreign_key "virtual_clinic_threads", "accounts"
  add_foreign_key "virtual_clinic_threads", "users"
  add_foreign_key "virtual_clinic_threads", "virtual_clinic_agents", column: "agent_id", on_delete: :cascade
  add_foreign_key "virtual_clinic_threads", "virtual_clinic_messages", column: "parent_message_id", on_delete: :cascade
  create_trigger("accounts_after_insert_row_tr", :generated => true, :compatibility => 1).
      on("accounts").
      after(:insert).
      for_each(:row) do
    "execute format('create sequence IF NOT EXISTS conv_dpid_seq_%s', NEW.id);"
  end

  create_trigger("conversations_before_insert_row_tr", :generated => true, :compatibility => 1).
      on("conversations").
      before(:insert).
      for_each(:row) do
    "NEW.display_id := nextval('conv_dpid_seq_' || NEW.account_id);"
  end

  create_trigger("camp_dpid_before_insert", :generated => true, :compatibility => 1).
      on("accounts").
      name("camp_dpid_before_insert").
      after(:insert).
      for_each(:row) do
    "execute format('create sequence IF NOT EXISTS camp_dpid_seq_%s', NEW.id);"
  end

  create_trigger("campaigns_before_insert_row_tr", :generated => true, :compatibility => 1).
      on("campaigns").
      before(:insert).
      for_each(:row) do
    "NEW.display_id := nextval('camp_dpid_seq_' || NEW.account_id);"
  end

end
