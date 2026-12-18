Rails.application.routes.draw do
  # AUTH STARTS
  mount_devise_token_auth_for 'User', at: 'auth', controllers: {
    confirmations: 'devise_overrides/confirmations',
    passwords: 'devise_overrides/passwords',
    sessions: 'devise_overrides/sessions',
    token_validations: 'devise_overrides/token_validations',
    omniauth_callbacks: 'devise_overrides/omniauth_callbacks'
  }, via: [:get, :post]

  post 'resend_confirmation', to: 'auth/resend_confirmations#create'

  # Public trackable WhatsApp link (Configurações → Pixel e Dados). No login.
  get 'w/:slug', to: 'tracked_links#show', as: :tracked_link_redirect

  ## renders the frontend paths only if its not an api only server
  if ActiveModel::Type::Boolean.new.cast(ENV.fetch('CW_API_ONLY_SERVER', false))
    root to: 'api#index'
  else
    root to: 'dashboard#index'

    get '/app', to: 'dashboard#index'
    get '/app/*params', to: 'dashboard#index'
    get '/app/accounts/:account_id/settings/inboxes/new/twitter', to: 'dashboard#index', as: 'app_new_twitter_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/microsoft', to: 'dashboard#index', as: 'app_new_microsoft_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/instagram', to: 'dashboard#index', as: 'app_new_instagram_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/tiktok', to: 'dashboard#index', as: 'app_new_tiktok_inbox'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_twitter_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_email_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_instagram_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/new/:inbox_id/agents', to: 'dashboard#index', as: 'app_tiktok_inbox_agents'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_instagram_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_tiktok_inbox_settings'
    get '/app/accounts/:account_id/settings/inboxes/:inbox_id', to: 'dashboard#index', as: 'app_email_inbox_settings'

    resource :widget, only: [:show]
    resource :simulator, only: [:show]
    namespace :survey do
      resources :responses, only: [:show]
    end
    # Public proposal page. No login: the prospect is not a customer yet, so the
    # token in the link plus the code the seller sends is what opens it.
    scope :proposals, module: :sales, as: :sales do
      get ':token', to: 'proposals#show', as: :proposal
      post ':token/unlock', to: 'proposals#unlock', as: :unlock_proposal
      post ':token/details', to: 'proposals#save_details', as: :proposal_details
      get ':token/termos', to: 'proposal_contracts#terms', as: :proposal_terms
      post ':token/termos', to: 'proposal_contracts#accept_terms', as: :proposal_accept_terms
      get ':token/contrato', to: 'proposal_contracts#contract', as: :proposal_contract
      post ':token/contrato', to: 'proposal_contracts#generate_contract', as: :proposal_generate_contract
      post ':token/contrato/verificar', to: 'proposal_contracts#verify_contract', as: :proposal_verify_contract
      get ':token/contrato/editar', to: 'proposal_contracts#edit_contract', as: :proposal_edit_contract
      get ':token/pagamento', to: 'proposals#checkout', as: :proposal_checkout
      post ':token/pagamento', to: 'proposals#pay', as: :proposal_pay
      get ':token/obrigado', to: 'proposals#payment_return', as: :proposal_payment_return
      get ':token/tokens', to: 'proposals#tokens', as: :proposal_tokens
      post ':token/tokens', to: 'proposals#save_token_card', as: :proposal_save_token_card
      get ':token/acompanhamento', to: 'proposals#status', as: :proposal_status
    end
    # A clinic's proposal for its patient: the token in the link plus the last 4 digits of the
    # patient's phone open it (Quotes::PublicController).
    scope :q, module: :quotes, as: :public_quote do
      get ':token', to: 'public#show', as: ''
      post ':token/unlock', to: 'public#unlock', as: :unlock
      post ':token/approve', to: 'public#approve', as: :approve
    end
    # Public renewal page of a license period: the token in the link is the
    # access, so the front desk can share it with whoever pays.
    scope :renovacao, module: :sales, as: :sales do
      get ':token', to: 'renewals#show', as: :renewal
      post ':token/aceite', to: 'renewals#accept', as: :renewal_accept
      post ':token/contrato', to: 'renewals#generate_contract', as: :renewal_contract
      post ':token/contrato/verificar', to: 'renewals#verify_contract', as: :renewal_verify_contract
      post ':token/pagamento', to: 'renewals#pay', as: :renewal_pay
      get ':token/obrigado', to: 'renewals#payment_return', as: :renewal_payment_return
    end
    # Public page of a commercial offer to an existing customer (CommercialOffer).
    scope :oferta, module: :sales, as: :sales do
      get ':token', to: 'offers#show', as: :offer
      post ':token/aceite', to: 'offers#accept', as: :offer_accept
      post ':token/pagamento', to: 'offers#pay', as: :offer_pay
    end
    # Public page where an older monthly customer registers the card of their
    # subscription, from the overdue notices: the token is signed and expires.
    scope 'cartao-assinatura', module: :sales, as: :sales do
      get ':token', to: 'subscription_cards#show', as: :subscription_card
      post ':token', to: 'subscription_cards#create'
    end
    resource :slack_uploads, only: [:show]
  end

  get '/health', to: 'health#show'
  get '/contact_avatars/:token', to: 'contact_avatar_previews#show', as: :contact_avatar_preview
  get '/api', to: 'api#index'
  namespace :api, defaults: { format: 'json' } do
    namespace :v1 do
      # ----------------------------------
      # start of account scoped api routes
      resources :accounts, only: [:create, :show, :update] do
        member do
          post :update_active_at
          get :cache_keys
          post :enable_feature
        end

        scope module: :accounts do
          namespace :actions do
            resource :contact_merge, only: [:create]
          end
          resource :bulk_actions, only: [:create]
          resource :mcp, only: [:update], controller: 'mcp'
          resources :redirect_tokens, only: [:create]
          resource :onboarding, only: [:update] do
            get :help_center_generation
          end
          resources :agents, only: [:index, :create, :update, :destroy] do
            post :bulk_create, on: :collection
            get :memberships, on: :member
          end
          get 'media_hub', to: 'media_hub#index', defaults: { format: :json }
          delete 'media_hub', to: 'media_hub#destroy', defaults: { format: :json }
          # Account-wide read of scheduled messages — powers the
          # "Conversas → Agendadas" left-nav entry. Create/update stay in
          # the existing per-conversation controller; destroy is exposed
          # here so the panel can cancel a pending row without having to
          # know its conversation id.
          get 'scheduled_messages', to: 'scheduled_messages#index', defaults: { format: :json }
          post 'scheduled_messages/conversation', to: 'scheduled_messages#conversation', defaults: { format: :json }
          delete 'scheduled_messages/:id', to: 'scheduled_messages#destroy', defaults: { format: :json }
          # Gestão → Agenda: the clinic's agenda read live from its ERP or calendar.
          get 'agenda', to: 'agenda#show', defaults: { format: :json }
          # Prontuário Auris (Padrão plan): the native Agenda's free slots, appointments and blocks.
          get 'agenda/slots', to: 'agenda_slots#index', defaults: { format: :json }
          # The registry in one answer, for the Agenda Agent's prompt.
          get 'agenda/catalog', to: 'agenda_catalog#show', defaults: { format: :json }
          namespace :captain do
            resource :preferences, only: [:show, :update]
            resources :assistants do
              member do
                post :playground
              end
              collection do
                get :tools
              end
              resources :inboxes, only: [:index, :create, :destroy], param: :inbox_id
              resources :scenarios
            end
            resources :assistant_responses
            resources :bulk_actions, only: [:create]
            resources :copilot_threads, only: [:index, :create] do
              resources :copilot_messages, only: [:index, :create]
            end
            resources :custom_tools do
              post :test, on: :collection
            end
            resources :documents, only: [:index, :show, :create, :destroy] do
              post :sync, on: :member
            end
            resource :tasks, only: [], controller: 'tasks' do
              post :rewrite
              post :summarize
              post :reply_suggestion
              post :label_suggestion
              post :follow_up
            end
          end
          resource :saml_settings, only: [:show, :create, :update, :destroy]
          resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
            delete :avatar, on: :member
            post :reset_access_token, on: :member
            post :reset_secret, on: :member
          end
          resources :contact_inboxes, only: [] do
            collection do
              post :filter
            end
          end
          resources :assignable_agents, only: [:index]
          resource :audit_logs, only: [:show]
          resource :retrospective, only: [:show]
          resources :activity_logs, only: [:index, :show] do
            get :export, on: :collection
          end
          resource :subscription, only: [:show] do
            get :catalog
            post :preview
            post :orders, action: :create_order
            get 'orders/:order_id', action: :order_status, as: :order
            post :token_card
          end
          resources :callbacks, only: [] do
            collection do
              post :register_facebook_page
              get :register_facebook_page
              post :facebook_pages
              post :reauthorize_page
            end
          end
          resources :canned_responses, only: [:index, :create, :update, :destroy]
          resources :automation_rules, only: [:index, :create, :show, :update, :destroy] do
            post :clone
          end
          resources :flows, only: [:index, :create, :show, :update, :destroy] do
            collection do
              get :templates
              post :import
            end
            resources :executions, only: [:index, :show], controller: 'flow_executions'
            member do
              post :duplicate
              get :export
              post :validate
              post :publish
              post :test
              post :run_now
              post :assistant
              post :archive
              post :unarchive
              post :stop_executions
              post :attachments
            end
          end
          resources :flow_executions, only: [:index] do
            post :stop, on: :member
          end
          resources :flow_folders, only: [:index, :create, :update, :destroy]
          resources :flow_variables, only: [:index, :create, :update, :destroy]
          resources :macros, only: [:index, :create, :show, :update, :destroy] do
            post :execute, on: :member
          end
          resources :sla_policies, only: [:index, :create, :show, :update, :destroy]
          resources :custom_roles, only: [:index, :create, :show, :update, :destroy]
          resources :agent_capacity_policies, only: [:index, :create, :show, :update, :destroy] do
            scope module: :agent_capacity_policies do
              resources :users, only: [:index, :create, :destroy]
              resources :inbox_limits, only: [:create, :update, :destroy]
            end
          end
          resources :campaigns, only: [:index, :create, :show, :update, :destroy] do
            collection do
              post :import_audience
              get :audience_preview
            end
            member do
              get :report
              get :runs
              post :pause
              post :resume
              post :end, action: :finish
            end
          end
          resources :audiences, only: [:index, :show, :create, :update, :destroy] do
            collection do
              post :preview
              post :import
            end
            member do
              get :contacts
              get :campaign_preview
              post :export
              post :snapshot
              post :add_contacts
              post :remove_contacts
            end
          end
          resources :funnel_stages, only: [:index, :show]
          resources :appointments, only: [] do
            collection do
              get :pending_attendance
              get :pending_confirmation
            end
          end
          resources :appointments, only: [:index, :create, :update], controller: 'native_appointments' do
            member do
              post :reschedule
              post :confirm
              post :arrive
              post :attend
              post :no_show
              post :cancel
            end
          end
          resources :schedule_blocks, only: [:index, :create, :destroy]
          resources :loss_reasons, only: [:index, :show]
          resources :secretary_resources, only: [] do
            get :lookup, on: :collection
          end
          resources :secretary_confirmation_send_logs, only: [:index, :create]
          resource :funnel, only: [:show], controller: 'funnel' do
            collection do
              post :move
              get :history
              get :conversation_status
              # Per-stage pagination — the board fetches the first page of
              # every stage on load and asks this endpoint for the rest as
              # the operator scrolls / clicks "Carregar mais".
              get 'stages/:stage_id/conversations', to: 'funnel#stage_conversations'
            end
          end
          # Clinic pipelines (funis da clínica), per contact. The Agendamento
          # stays on `funnel` above.
          resources :pipelines, only: [:index, :show, :create, :update, :destroy] do
            member do
              post :archive
              post :unarchive
              get :automations
              get :board
              get 'stages/:stage_id/entries', action: :stage_entries
            end
            scope module: :pipelines do
              resources :stages, only: [:create, :update, :destroy] do
                post :reorder, on: :collection
              end
              resources :entries, only: [:create]
            end
          end
          resources :pipeline_entries, only: [:destroy] do
            member do
              patch :move
              get :events
            end
          end
          resources :dashboard_apps, only: [:index, :show, :create, :update, :destroy]
          namespace :channels do
            resource :twilio_channel, only: [:create]
          end
          resources :mentions, only: [] do
            collection do
              get :unseen
            end
          end
          resources :conversations, only: [:index, :create, :show, :update, :destroy] do
            collection do
              get :meta
              get :search
              post :filter
              post :presence_subscribe_bulk
            end
            scope module: :conversations do
              resources :messages, only: [:index, :create, :destroy, :update] do
                member do
                  post :translate
                  post :retry
                  patch :edit_content
                end
                resources :attachments, only: [:update]
                scope module: :messages do
                  resource :reactions, only: [:create]
                end
              end
              resources :scheduled_messages, only: [:index, :create, :update, :destroy]
              resources :recurring_scheduled_messages, only: [:index, :create, :update, :destroy]
              resources :follow_ups, only: [:index, :create, :update]
              resources :flow_executions, only: [:index, :create]
              resources :assignments, only: [:create]
              resources :labels, only: [:create, :index]
              resource :participants, only: [:show, :create, :update, :destroy]
              resource :direct_uploads, only: [:create]
              resource :draft_messages, only: [:show, :update, :destroy]
              resource :appointments, only: [:show, :update]
            end
            member do
              post :mute
              post :unmute
              post :transcript
              get :transcript_pdf
              post :toggle_status
              post :toggle_priority
              post :toggle_ai_status
              post :toggle_typing_status
              post :presence_subscribe
              post :update_last_seen
              post :unread
              post :custom_attributes
              get :attachments
              get :previous
              get :inbox_assistant
              get :reporting_events if ChatwootApp.enterprise?
            end
          end

          namespace :internal_chat do
            resource :search, only: [:show], controller: 'search'
            resources :categories, only: [:index, :create, :update, :destroy]
            resources :channels, only: [:index, :create, :show, :update, :destroy] do
              member do
                post :archive
                post :unarchive
                post :toggle_typing_status
                post :mark_read
                post :mark_unread
              end
              resources :members, controller: 'channel_members', only: [:index, :create, :update, :destroy]
              resources :agents, controller: 'channel_agents', only: [:index, :create, :destroy]
              resources :messages, only: [:index, :create, :update, :destroy] do
                member do
                  post :pin
                  delete :unpin
                  get :thread
                end
              end
              resource :draft, only: [:update, :destroy]
            end
            resources :messages, only: [] do
              resources :reactions, only: [:create, :destroy]
            end
            resources :polls, only: [:create] do
              member do
                post :vote
                delete :vote, action: :unvote
              end
            end
            resources :drafts, only: [:index]
          end

          resources :search, only: [:index] do
            collection do
              get :conversations
              get :messages
              get :contacts
              get :articles
            end
          end

          resources :companies, only: [:index, :show, :create, :update, :destroy] do
            collection do
              get :search
            end
            member do
              post :destroy_custom_attributes
              delete :avatar
            end
            scope module: :companies do
              resources :contacts, only: [:index, :create, :destroy] do
                collection do
                  get :search
                end
              end
              resources :conversations, only: [:index]
              resources :notes, only: [:index]
            end
          end
          resources :groups, only: [:create]
          resources :patients, only: [:index, :show, :create, :update, :destroy] do
            post :merge, on: :member
            resources :insurances, only: [:index, :create, :update, :destroy], module: :patients
          end
          resources :clinic_units, only: [:index, :show, :create, :update] do
            scope module: :clinic_units do
              resources :insurers, only: [:index, :show, :create, :update]
              resources :private_payment_methods, only: [:index, :create, :update]
              resources :price_tables, only: [:index, :create, :update]
              resources :procedure_categories, only: [:index, :create, :update]
              resources :procedures, only: [:index, :create, :update]
            end
          end
          # The items of the clinic's ERP, to link the clinic records to them.
          get 'erp_catalog/:category', to: 'erp_catalog#index', as: :erp_catalog
          get 'erp_catalog/:category/resolve', to: 'erp_catalog#resolve', as: :erp_catalog_resolve
          resource :clinic_ai_profile, only: [:show, :update]
          resource :clinic_context, only: [:show]
          resource :clinic_readiness, only: [:show], controller: 'clinic_readiness'
          resource :clinic_setup, only: [:show, :update] do
            post :complete
            get :catalog
            put :insurers, action: :update_insurers
            put :procedures, action: :update_procedures
            post :professionals, action: :save_professional
          end
          resources :professionals, only: [:index, :show, :create, :update] do
            resources :prices, only: [:index, :create, :update], module: :professionals
            resource :access, only: [:create, :update, :destroy], module: :professionals
          end
          namespace :clinic_context do
            resource :search, only: [:create]
          end
          # The professional login's own screens: Minha agenda and Meus pacientes.
          get 'my_agenda', to: 'my_agenda#show', defaults: { format: :json }
          resources :my_patients, only: [:index, :show]
          # Prontuário eletrônico: the professional's entries, the reception's list (no content) and the templates.
          resources :clinical_records, only: [:index, :create, :update, :destroy] do
            member do
              post :finalize
              post :addendum
            end
          end
          resources :medical_records, only: [:index]
          # Propostas (Padrão plan): the clinic's proposals for its patients.
          resources :quotes, only: [:index, :show, :create, :update, :destroy] do
            get :suggested_price, on: :collection
            member do
              post :send, action: :deliver
              post :approve
              post :reject
              post :mark_financing
              post :execute
            end
          end
          # Financeiro › Contas a receber (Padrão plan): installments, manual invoices and payments.
          resources :receivables, only: [:index, :create] do
            collection do
              get 'invoices/:invoice_id', action: :show_invoice
              post 'invoices/:invoice_id/cancel', action: :cancel_invoice
              post 'installments/:installment_id/payments', action: :register_payment
              post 'payments/:payment_id/cancel', action: :cancel_payment
            end
          end
          resources :clinical_form_templates, only: [:index, :create, :update]
          resources :plan_upgrade_events, only: [:create]
          resources :contacts, only: [:index, :show, :update, :create, :destroy] do
            collection do
              get :active
              get :search
              post :filter
              post :import
              post :export
              post :export_download
            end
            member do
              get :contactable_inboxes
              post :destroy_custom_attributes
              post :marketing_opt_out
              post :ai_status
              post :sync_group
              delete :avatar
            end
            scope module: :contacts do
              resources :conversations, only: [:index]
              resources :appointments, only: [:index]
              resources :pipeline_entries, only: [:index]
              resources :contact_inboxes, only: [:create]
              resources :group_members, only: [:index, :create, :destroy] do
                patch ':member_id', to: 'group_members#update', on: :collection
              end
              resource :group_metadata, only: [:update]
              resource :group_invite, only: [:show] do
                post :revoke, on: :member
              end
              resources :group_join_requests, only: [:index] do
                post :handle, on: :collection
              end
              resource :group_admin, only: [:update], controller: 'group_admin' do
                post :leave, on: :member
              end
              resources :labels, only: [:create, :index]
              resources :notes
              get :attachments, to: 'attachments#index'
              post :call, on: :member, to: 'calls#create' if ChatwootApp.enterprise?
            end
          end
          resources :csat_survey_responses, only: [:index] do
            collection do
              get :metrics
              get :download
            end
            member do
              patch :update if ChatwootApp.enterprise?
            end
          end
          resources :applied_slas, only: [:index] do
            collection do
              get :metrics
              get :download
            end
          end
          resources :reporting_events, only: [:index] if ChatwootApp.enterprise?

          resources :whatsapp_calls, only: [:show] do
            member do
              post :accept
              post :reject
              post :terminate
            end
            collection do
              post :initiate
            end
          end

          resources :custom_attribute_definitions, only: [:index, :show, :create, :update, :destroy]
          resources :custom_filters, only: [:index, :show, :create, :update, :destroy]
          resources :inboxes, only: [:index, :show, :create, :update, :destroy] do
            post :provision_simulator, on: :collection
            get :assignable_agents, on: :member
            get :campaigns, on: :member
            get :agent_bot, on: :member
            post :set_agent_bot, on: :member
            post :setup_channel_provider, on: :member
            post :import_whatsapp_session, on: :member
            post :request_pairing_code, on: :member
            post :disconnect_channel_provider, on: :member
            post :toggle_reconnection, on: :member
            post :convert_provider, on: :member
            delete :avatar, on: :member
            post :sync_templates, on: :member
            get :health, on: :member
            post :recheck_payment_issue, on: :member
            post :register_webhook, on: :member
            post :reset_secret, on: :member
            post :on_whatsapp, on: :member
            post :enable_whatsapp_calling, on: :member
            post :disable_whatsapp_calling, on: :member
            post :set_inbound_calls, on: :member
            if ChatwootApp.enterprise?
              resource :conference, only: %i[create destroy], controller: 'conference' do
                get :token, on: :member
              end
            end

            resource :ai_schedule, only: [:show, :update], controller: 'inbox_ai_schedules'
            resource :csat_template, only: [:show, :create], controller: 'inbox_csat_templates' do
              post :analyze, on: :collection
              post :link, on: :member
              get :available_templates, on: :member
            end
          end

          resources :inbox_members, only: [:create, :show], param: :inbox_id do
            collection do
              delete :destroy
              patch :update
            end
          end
          resources :labels, only: [:index, :show, :create, :update, :destroy]
          resources :access_profiles, only: [:index, :show, :create, :update, :destroy] do
            collection do
              get :catalog
            end
          end

          resources :marketing_integrations, only: [:index, :show, :create, :update, :destroy] do
            member do
              get :pixel_events
            end
            resources :pixels, only: [:index, :create, :update, :destroy], controller: 'marketing_pixels'
            resources :ad_accounts, only: [:index, :create, :update, :destroy], controller: 'marketing_ad_accounts' do
              collection do
                post :sync
              end
            end
          end
          resources :conversion_events, only: [:index, :show, :create, :update, :destroy]
          resources :tracked_links, only: [:index, :create, :update, :destroy]

          resources :notifications, only: [:index, :update, :destroy] do
            collection do
              post :read_all
              get :unread_count
              post :destroy_all
            end
            member do
              post :snooze
              post :unread
            end
          end
          resource :notification_settings, only: [:show, :update]

          resources :operations_notifications, only: [:index] do
            collection do
              get :pending
            end
            member do
              post :acknowledge
            end
          end

          # Signs a re-signature campaign token from the dashboard. The public
          # sales-checkout flow signs by a different (unauthenticated) path.
          resources :terms_acceptances, only: [], param: :token do
            member do
              post :sign
            end
          end

          resources :teams do
            resources :team_members, only: [:index, :create] do
              collection do
                delete :destroy
                patch :update
              end
            end
          end

          resources :tickets, only: [:index, :show, :create, :update] do
            collection do
              get :pending_count
            end
            member do
              post :add_comment
              post :approve
              post :reject
            end
          end
          resource :ticket_approval, only: [:update]

          # Assignment V2 Routes
          resources :assignment_policies do
            resources :inboxes, only: [:index, :create, :destroy], module: :assignment_policies
          end

          resources :inboxes, only: [] do
            resource :assignment_policy, only: [:show, :create, :destroy], module: :inboxes
          end

          namespace :twitter do
            resource :authorization, only: [:create]
          end

          namespace :microsoft do
            resource :authorization, only: [:create]
          end

          namespace :google do
            resource :authorization, only: [:create]
          end

          namespace :instagram do
            resource :authorization, only: [:create]
          end

          namespace :tiktok do
            resource :authorization, only: [:create]
          end

          namespace :notion do
            resource :authorization, only: [:create]
          end

          namespace :whatsapp do
            resource :authorization, only: [:create]
            post 'zapi/:inbox_id/rotate_webhook_token', to: 'zapi_webhook_tokens#create'
          end

          resources :webhooks, only: [:index, :create, :update, :destroy]
          namespace :integrations do
            resources :apps, only: [:index, :show]
            resources :hooks, only: [:show, :create, :update, :destroy] do
              member do
                post :process_event
              end
            end
            resource :slack, only: [:create, :update, :destroy], controller: 'slack' do
              member do
                get :list_all_channels
              end
            end
            resource :dyte, controller: 'dyte', only: [] do
              collection do
                post :create_a_meeting
                post :add_participant_to_meeting
              end
            end
            resource :shopify, controller: 'shopify', only: [:destroy] do
              collection do
                post :auth
                get :orders
              end
            end
            resource :linear, controller: 'linear', only: [] do
              collection do
                delete :destroy
                get :teams
                get :team_entities
                post :create_issue
                post :link_issue
                post :unlink_issue
                get :search_issue
                get :linked_issues
              end
            end
            resource :notion, controller: 'notion', only: [] do
              collection do
                delete :destroy
              end
            end
          end
          resources :working_hours, only: [:update]

          resources :portals do
            member do
              patch :archive
              delete :logo
              post :send_instructions
              get :ssl_status
            end
            resources :categories do
              post :reorder, on: :collection
            end
            namespace :articles do
              resource :bulk_actions, only: [] do
                post :translate
                patch :update_status
                delete :delete_articles
              end
            end
            resources :articles do
              post :reorder, on: :collection
            end
          end

          resources :upload, only: [:create]
        end
      end
      # end of account scoped api routes
      # ----------------------------------

      namespace :integrations do
        resources :webhooks, only: [:create]
      end

      # Frontend API endpoint to trigger SAML authentication flow
      post 'auth/saml_login', to: 'auth#saml_login'

      resource :profile, only: [:show, :update] do
        delete :avatar, on: :collection
        member do
          post :availability
          post :auto_offline
          put :set_active_account
          post :resend_confirmation
          post :reset_access_token
          post :dismiss_release
        end

        # MFA routes
        scope module: 'profile' do
          resource :mfa, controller: 'mfa', only: [:show, :create, :destroy] do
            post :verify
            post :backup_codes
          end
          resources :inbox_signatures, only: %i[index show update destroy], param: :inbox_id
          resources :sessions, only: [:index, :destroy]
          resources :oauth_applications, only: [:index, :destroy]
        end
      end

      namespace :oauth do
        resource :authorization, only: [:show, :create]
      end

      resource :notification_subscriptions, only: [:create, :destroy]

      resources :releases, only: [:index]

      resources :erp_sources, only: [:index]
      resources :secretary_confirmations, only: [:index]

      # Account setup for super admins, used by the MCP Auris admin tools: read
      # with any token, edited with the personal access token only.
      namespace :super_admin, module: :auris_admin do
        resources :accounts, only: [:index] do
          member do
            get :secretary_context
            patch :follow_up, to: 'account_settings#follow_up'
            patch :ai_config, to: 'account_settings#ai_config'
          end
          resources :prompts, only: %i[create update], controller: 'account_prompts'
          resources :special_scenarios, only: %i[create update], controller: 'secretary_special_scenarios'
          resources :resources, only: %i[create update], controller: 'secretary_resources'
          resources :confirmations, only: %i[create update], controller: 'secretary_confirmations'
          resources :integrations, only: %i[update], param: :erp_source_id, controller: 'account_integrations'
        end
        resource :secretary_prompt, only: [:show]
        # Hiring records for the legal, sales and finance teams: read only.
        resource :contracting_records, only: [] do
          %i[search legal terms_text billing timeline reservations proof_link contract_link].each { |action| get action }
        end
        get 'contracting_records/downloads/:token', to: 'contracting_record_downloads#show', as: :contracting_record_download,
                                                    constraints: { token: %r{[^/]+} }
      end

      resources :languages, only: [:index]

      namespace :widget do
        resource :direct_uploads, only: [:create]
        resource :config, only: [:create]
        resource :redirect_token, only: [:create]
        resources :campaigns, only: [:index]
        resources :events, only: [:create]
        resources :messages, only: [:index, :create, :update] do
          resource :reactions, only: [:create]
        end
        resources :conversations, only: [:index, :create] do
          collection do
            post :destroy_custom_attributes
            post :set_custom_attributes
            post :update_last_seen
            post :toggle_typing
            post :transcript
            get  :toggle_status
          end
        end
        resource :contact, only: [:show, :update] do
          collection do
            post :destroy_custom_attributes
            patch :set_user
          end
        end
        resources :inbox_members, only: [:index]
        resources :labels, only: [:create, :destroy]
        namespace :integrations do
          resource :dyte, controller: 'dyte', only: [] do
            collection do
              post :add_participant_to_meeting
            end
          end
        end
      end
    end

    namespace :v2 do
      resources :accounts, only: [:create] do
        scope module: :accounts do
          resources :summary_reports, only: [] do
            collection do
              get :agent
              get :team
              get :inbox
              get :label
              get :origem
              get :channel
              get :funnel
              get :funnel_conversion
              get :funnel_conversion_campaigns
              get :funnel_conversion_drilldown
              get :campaign_analytics
            end
          end
          resources :reports, only: [:index] do
            collection do
              get :summary
              get :bot_summary
              get :agents
              get :inboxes
              get :labels
              get :origem
              get :teams
              get :conversations
              get :conversations_summary
              get :conversation_traffic
              get :bot_metrics
              get :inbox_label_matrix
              get :first_response_time_distribution
              get :outgoing_messages_count
            end
          end
          resource :year_in_review, only: [:show]
          resource :home, only: [:show], controller: 'home' do
            get :drilldown
            get :section
          end
          resources :live_reports, only: [] do
            collection do
              get :conversation_metrics
              get :grouped_conversation_metrics
            end
          end
          resources :ia_human_distribution_reports, only: [:index] do
            collection { get :distribution }
          end
          resources :message_failure_reports, only: [:index]
          resources :follow_up_reports, only: [:index] do
            collection { get :in_progress }
          end
          resources :appointment_reports, only: [:index] do
            collection { get :summary }
          end
          namespace :virtual_clinic do
            resource :config, only: [:show]
            resource :status, only: [:show]
            resource :layout, only: %i[show update destroy]
            resources :alerts, only: [:index] do
              collection { post :acknowledge }
            end
            get 'assets', to: 'assets#index'
            get 'assets/*path', to: 'assets#show', format: false, as: :asset
            resource :settings, only: [:update]
            resource :summary, only: %i[show update]
            resources :skills, only: %i[index create update destroy]
            resources :agents, only: %i[index create update destroy]
            resources :memories, only: %i[index create update destroy]
            resources :routines, only: %i[index create update destroy]
            resources :runs, only: [:index] do
              member { post :stop }
            end
            resource :upgrade_interest, only: [:create]
            resource :profile, only: [:update]
            resource :activity, only: [:show]
            resources :pins, only: %i[index create destroy] do
              member { get :data }
            end
            resources :pending_actions, only: [:index] do
              member do
                post :approve
                post :refuse
              end
            end
            resources :threads, only: [:show], param: :persona do
              member do
                post :messages
                post :reset
                post :stop
                post :read
              end
            end
          end
          resources :meta_templates, only: %i[index create update destroy] do
            collection do
              get :kit
              post :install_follow_up
              post :sync
              post :upload_header_media
              get :analytics, action: :inbox_analytics
            end
            member do
              get :analytics
            end
          end
        end
      end
    end
  end

  if ChatwootApp.enterprise?
    namespace :enterprise, defaults: { format: 'json' } do
      namespace :api do
        namespace :v1 do
          resources :accounts do
            member do
              post :checkout
              post :subscription
              get :limits
              post :toggle_deletion
              post :topup_checkout
            end
          end
        end
      end

      post 'webhooks/stripe', to: 'webhooks/stripe#process_payload'
      post 'webhooks/firecrawl', to: 'webhooks/firecrawl#process_payload'
    end
  end

  # ----------------------------------------------------------------------
  # Routes for platform APIs
  namespace :platform, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :users, only: [:create, :show, :update, :destroy] do
          member do
            get :login
            post :token
          end
        end
        resources :agent_bots, only: [:index, :create, :show, :update, :destroy] do
          delete :avatar, on: :member
        end
        resources :accounts, only: [:index, :create, :show, :update, :destroy] do
          resources :account_users, only: [:index, :create] do
            collection do
              delete :destroy
            end
          end
          resources :email_channel_migrations, only: [:create]
        end

        # Billing automation: issue the monthly token invoices without anybody
        # opening the super admin.
        namespace :financial do
          resources :invoices, only: [:create] do
            collection do
              post :preview
            end
          end
          resources :accounts, only: [:index]
        end
      end
    end
  end

  # ----------------------------------------------------------------------
  # Routes for inbox APIs Exposed to contacts
  namespace :public, defaults: { format: 'json' } do
    namespace :api do
      namespace :v1 do
        resources :inboxes do
          scope module: :inboxes do
            resources :contacts, only: [:create, :show, :update] do
              resources :conversations, only: [:index, :create, :show] do
                member do
                  post :toggle_status
                  post :toggle_typing
                  post :update_last_seen
                end

                resources :messages, only: [:index, :create, :update]
              end
            end
          end
        end

        resources :csat_survey, only: [:show, :update]
      end
    end
  end

  get 'hc/:slug', to: 'public/api/v1/portals#show'
  get 'hc/:slug/sitemap.xml', to: 'public/api/v1/portals#sitemap'
  get 'hc/:slug/:locale', to: 'public/api/v1/portals#show'
  get 'hc/:slug/:locale/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/:locale/categories', to: 'public/api/v1/portals/categories#index'
  get 'hc/:slug/:locale/categories/:category_slug', to: 'public/api/v1/portals/categories#show'
  get 'hc/:slug/:locale/categories/:category_slug/articles', to: 'public/api/v1/portals/articles#index'
  get 'hc/:slug/articles/:article_slug.png', to: 'public/api/v1/portals/articles#tracking_pixel'
  get 'hc/:slug/articles/:article_slug', to: 'public/api/v1/portals/articles#show'

  # ----------------------------------------------------------------------
  # Used in mailer templates
  resource :app, only: [:index] do
    resources :accounts do
      resources :conversations, only: [:show]
    end
  end

  # ----------------------------------------------------------------------
  # Routes for channel integrations
  mount Integrations::Facebook::WebhookServer, at: 'bot'
  get 'webhooks/twitter', to: 'api/v1/webhooks#twitter_crc'
  post 'webhooks/twitter', to: 'api/v1/webhooks#twitter_events'
  post 'webhooks/line/:line_channel_id', to: 'webhooks/line#process_payload'
  post 'webhooks/telegram/:bot_token', to: 'webhooks/telegram#process_payload'
  post 'webhooks/flows/:token', to: 'webhooks/flows#create'
  post 'webhooks/sms/:phone_number', to: 'webhooks/sms#process_payload'
  get 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#verify'
  post 'webhooks/whatsapp/:phone_number', to: 'webhooks/whatsapp#process_payload'
  get 'webhooks/instagram', to: 'webhooks/instagram#verify'
  post 'webhooks/instagram', to: 'webhooks/instagram#events'
  post 'webhooks/tiktok', to: 'webhooks/tiktok#events'
  post 'webhooks/shopify', to: 'webhooks/shopify#events'
  post 'webhooks/clickup', to: 'webhooks/clickup#process_payload'
  # Payment confirmations for the commercial flow. Kept apart from the Chatwoot
  # Cloud billing webhook, which listens on the enterprise namespace.
  post 'webhooks/commercial/stripe', to: 'webhooks/commercial/stripe#process_payload'
  post 'webhooks/commercial/asaas', to: 'webhooks/commercial/asaas#process_payload'
  post 'webhooks/commercial/inter/:token', to: 'webhooks/commercial/inter#process_payload'
  post 'webhooks/commercial/autentique/:token', to: 'webhooks/commercial/autentique#process_payload'

  namespace :twitter do
    resource :callback, only: [:show]
  end

  namespace :linear do
    resource :callback, only: [:show]
  end

  namespace :shopify do
    resource :callback, only: [:show]
  end

  namespace :twilio do
    resources :callback, only: [:create]
    resources :delivery_status, only: [:create]

    if ChatwootApp.enterprise?
      post 'voice/call/:phone', to: 'voice#call_twiml', as: :voice_call
      post 'voice/status/:phone', to: 'voice#status', as: :voice_status
      post 'voice/conference_status/:phone', to: 'voice#conference_status', as: :voice_conference_status
      post 'voice/recording_status/:phone', to: 'voice#recording_status', as: :voice_recording_status
    end
  end

  get 'microsoft/callback', to: 'microsoft/callbacks#show'
  get 'google/callback', to: 'google/callbacks#show'
  get 'instagram/callback', to: 'instagram/callbacks#show'
  get 'tiktok/callback', to: 'tiktok/callbacks#show'
  get 'notion/callback', to: 'notion/callbacks#show'
  # ----------------------------------------------------------------------
  # Routes for external service verifications
  get '/manifest.json' => 'manifest#show'
  # OAuth 2.1 for the Auris MCP connectors: Doorkeeper issues the tokens;
  # registration, metadata and the authorize hand-off are ours.
  use_doorkeeper do
    skip_controllers :authorizations, :applications, :authorized_applications, :token_info
  end
  get 'oauth/authorize', to: 'oauth/authorizations#new'
  post 'oauth/register', to: 'oauth/registrations#create'
  get '.well-known/oauth-authorization-server', to: 'oauth/metadata#show'

  get '.well-known/assetlinks.json' => 'android_app#assetlinks'
  get '.well-known/apple-app-site-association' => 'apple_app#site_association'
  get '.well-known/microsoft-identity-association.json' => 'microsoft#identity_association'
  get '.well-known/cf-custom-hostname-challenge/:id', to: 'custom_domains#verify'

  # ----------------------------------------------------------------------
  # Internal Monitoring Routes
  require 'sidekiq/web'
  require 'sidekiq/cron/web'

  devise_for :super_admins, path: 'super_admin', controllers: { sessions: 'super_admin/devise/sessions' },
                            skip: [:passwords, :registrations, :confirmations]
  devise_scope :super_admin do
    get 'super_admin/logout', to: 'super_admin/devise/sessions#destroy'
    namespace :super_admin do
      root to: 'dashboard#index'

      resource :app_config, only: [:show, :create]
      # Rotates the secret the automation and macro webhooks are signed with (Settings → Automations).
      resource :automation_webhook_secret, only: [:create]
      resource :push_diagnostics, only: [:show, :create] do
        post :destroy_subscriptions, on: :collection
      end

      # Namespace for one-off actions on the ClickUp integration surfaced
      # under Super Admin → ClickUp. Currently only exposes the manual
      # webhook (re-)registration trigger — the rest of the config is
      # driven by the shared app_configs form.
      namespace :integrations do
        resource :clickup, only: [], controller: 'clickup' do
          post :register_webhook
        end

        # Stripe credential check behind Super Admin → Settings → Stripe. The
        # key is saved by the shared app_configs form; this only validates it.
        resource :stripe, only: [], controller: 'stripe' do
          post :test_connection
        end

        # Token check behind Super Admin → Settings → Autentique.
        resource :autentique, only: [], controller: 'autentique' do
          post :test_connection
        end

        # The Google account the clinics share their calendars with, read by
        # Gestão → Agenda. Connected under Super Admin → Settings → Google.
        resource :agenda_google, only: [], controller: 'agenda_google' do
          post :connect
          get :callback
          post :test_connection
          delete :disconnect
        end
      end

      # Financeiro: Stripe-backed screens for products, account links,
      # subscriptions and invoices.
      namespace :commercial do
        resource :contract, only: [:show], controller: 'contracts' do
          get :data
          patch :settings
          post :templates
          get 'templates/:version', action: :template_version, as: :template_version
          post :preview
          get :signer
        end

        resources :reservations, only: [:index], controller: 'reservations' do
          collection do
            get :data
          end
          member do
            post :waive_token_card
            post :enable_boleto
            post :enable_card_recurring
            post :cancel
            post :register_payment
            # kept until every operator is on the new UI bundle
            post :register_asaas_payment
          end
        end

        resources :discounts, only: [:index, :create, :update], controller: 'discounts' do
          collection do
            get :data
          end
        end

        resources :offers, only: [:index, :create], controller: 'offers' do
          collection do
            get :data
            get :accounts
            get :customer
            post :preview
          end
          member do
            post :cancel
          end
        end

        resources :quotes, only: [:index, :create], controller: 'quotes' do
          collection do
            get :data
            get :prospects
            post :preview
          end
          member do
            post :reserve
          end
        end
      end

      namespace :financial do
        resources :products, only: [:index, :create, :update, :destroy], controller: 'products' do
          collection do
            get :data
          end
          member do
            post :prices
          end
        end

        # The link is keyed by the account it belongs to, so the account id is
        # the member param instead of an id of its own.
        resources :customer_links, only: [:index, :update, :destroy], param: :account_id, controller: 'customer_links' do
          collection do
            get :data
          end
          member do
            post :customer
            post :token_billing
            post :token_boleto
          end
        end

        resources :subscriptions, only: [:index, :create], controller: 'subscriptions' do
          collection do
            get :data
          end
        end

        resources :invoices, only: [:index, :create], controller: 'invoices' do
          collection do
            get :data
          end
          member do
            post :pay
          end
        end

        resources :pix_renewals, only: [:index], controller: 'pix_renewals' do
          collection do
            get :data
            post :register_sale
            # "Cadastrar assinatura".
            post :registration, to: 'renewal_registrations#create'
            get 'registration/options', to: 'renewal_registrations#options'
            get 'registration/suggestion', to: 'renewal_registrations#suggestion'
            post 'registration/preview', to: 'renewal_registrations#preview'
          end
          member do
            post :invoice
            post :pay
            post :cancel
            post :enable_option
            post :adjust_amount
          end
        end

        resources :coupons, only: [:index, :create, :destroy], controller: 'coupons' do
          collection do
            get :data
          end
        end

        resources :token_billings, only: [:index, :create], controller: 'token_billings' do
          collection do
            get :data
            post :preview
          end
        end

        resources :price_adjustments, only: [:index, :create], controller: 'price_adjustments' do
          collection do
            get :data
            post :preview
          end
          member do
            post :cancel
          end
        end
      end

      # order of resources affect the order of sidebar navigation in super admin
      resources :terms_acceptances, only: [:index, :show] do
        collection do
          get :data
        end
      end

      resources :terms_acceptance_requests, only: [:index, :new, :create, :show, :destroy] do
        collection do
          get :data
          get :manager_roster
          post :preview
        end
        member do
          get :report
          post :cancel_account
        end
      end

      resources :accounts, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        post :seed, on: :member
        post :reset_cache, on: :member
        post :provision_simulator_inbox, on: :member
        post :dashboard_migration, on: :member
        resource :secretary, only: [:show], controller: 'account_secretaries'
      end
      resources :users, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
        post :extend_mfa_grace, on: :member
        post :impersonate, on: :member
      end

      resources :access_tokens, only: [:index, :show]
      resources :installation_configs, only: [:index, :new, :create, :show, :edit, :update]
      resources :agent_bots, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        delete :avatar, on: :member, action: :destroy_avatar
      end
      resources :platform_apps, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :funnel_stages, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :loss_reasons, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :secretary_versions, only: [:index, :new, :create, :show, :edit, :update] do
        post :regenerate_secret, on: :member
      end
      resources :secretary_special_scenarios, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :secretary_resources, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :secretary_confirmations, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :secretary_prompts, only: [:index, :new, :create, :show, :edit, :update]
      resources :account_prompts, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :ai_tools, only: [:index, :new, :create, :show, :edit, :update]
      resources :procedure_category_kinds, only: [:index, :new, :create, :show, :edit, :update]
      resources :account_ai_profiles, only: [:index, :new, :create, :show, :edit, :update]
      resources :account_ai_tools, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :account_integrations, only: [:index, :new, :create, :show, :edit, :update, :destroy] do
        get :configure, on: :collection
      end
      resources :auris_configs, only: [:index, :new, :create, :show, :edit, :update]
      resources :account_auris_configs, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :account_statuses, only: [:index, :show, :edit, :update]
      resources :ai_providers, only: [:index, :new, :create, :show, :edit, :update]
      resources :ai_models, only: [:index, :new, :create, :show, :edit, :update]
      resources :erp_sources, only: [:index, :new, :create, :show, :edit, :update, :destroy]
      resources :operations_notifications, only: [:index, :new, :create, :show, :destroy] do
        get :acks, on: :member
      end
      resources :login_events, only: [:index] do
        get :data, on: :collection
        get :activity, on: :collection
      end
      # What super admins changed through the API (the MCP Auris admin tools).
      resources :api_activity_logs, only: [:index]
      # Previous values of the prompts, scenarios, reminders, follow-up and AI setup (FieldVersionable).
      resources :field_versions, only: [:index] do
        post :restore, on: :member
      end
      resources :platform_banners
      resource :instance_status, only: [:show]
      namespace :reports do
        resource :inbox_status, only: [:show], controller: :inbox_status do
          get :data, on: :member
        end
        resource :health_score, only: [:show], controller: :health_score do
          get :data, on: :member
        end
        resource :follow_up_audit, only: [:show], controller: :follow_up_audit do
          get :data, on: :member
        end
      end
      resources :inboxes, only: [], module: :inboxes do
        resource :baileys_connection, only: [:show, :create, :destroy]
      end

      resource :settings, only: [:show] do
        get :refresh, on: :collection
      end

      # resources that doesn't appear in primary navigation in super admin
      resources :account_users, only: [:new, :create, :show, :destroy]

      namespace :profile do
        resource :mfa, only: [:show, :create, :destroy], controller: 'mfa' do
          collection do
            post :verify
            post :backup_codes
          end
        end
      end

      namespace :sessions do
        resource :mfa_challenge, only: [:show, :create], controller: 'mfa_challenge'
      end
    end
    # Mounted outside the Administrate controllers, so the console's own
    # section guard never runs here — a finance-only or commercial-only admin
    # would otherwise reach the queues (and every job's arguments) by typing the URL.
    authenticated :super_admin, ->(super_admin) { !super_admin.restricted? } do
      mount Sidekiq::Web => '/monitoring/sidekiq'
    end
  end

  namespace :installation do
    get 'onboarding', to: 'onboarding#index'
    post 'onboarding', to: 'onboarding#create'
  end

  # ---------------------------------------------------------------------
  # Routes for swagger docs
  get '/swagger/*path', to: 'swagger#respond'
  get '/swagger', to: 'swagger#respond'

  # ----------------------------------------------------------------------
  # Routes for testing
  resources :widget_tests, only: [:index] unless Rails.env.production?
end
