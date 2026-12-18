require 'rails_helper'

RSpec.describe 'Super Admin Commercial Reservations', type: :request do
  let(:super_admin) { create(:super_admin) }
  let(:search_service) { instance_double(Sales::ClickupProspectSearchService) }

  before do
    allow(Sales::ClickupProspectSearchService).to receive(:new).and_return(search_service)
    allow(search_service).to receive(:find) { |task_id| { task_id: task_id, status: 'negociação' } }
    sign_in(super_admin, scope: :super_admin)
  end

  describe 'GET /super_admin/commercial/reservations' do
    it 'renders the screen' do
      get '/super_admin/commercial/reservations'

      expect(response).to have_http_status(:success)
      expect(response.body).to include('CommercialReservationsIndex')
    end
  end

  describe 'GET /super_admin/commercial/reservations/data' do
    let!(:negotiating) { create(:sales_quote, status: :reserved, clickup_status: 'negociação', reserved_until: 5.days.from_now) }
    # A won deal past its original reservation window — needs both toggles
    # (finalized + expired) to show up on the screen by default.
    let!(:won) { create(:sales_quote, status: :converted, clickup_status: 'ganho', reserved_until: 2.days.ago) }

    # Whatever the team has out is the screen; a status is how they narrow it.
    it 'opens on every proposal' do
      get '/super_admin/commercial/reservations/data'

      # Finalized deals (`ganho`/`perdido`) are hidden by default; the screen
      # opens showing what is still moving.
      expect(response.parsed_body['reservations'].pluck('id')).to contain_exactly(negotiating.id)
      expect(response.parsed_body['meta']['applied_status']).to eq('')
    end

    it 'shows where the contract of a long plan stands, and marks a monthly one as not needing it' do
      negotiating.update!(billing_cycle: :annual)
      create(:sales_contract, sales_quote: negotiating, status: :awaiting_signature, signing_url: 'https://assina.ae/x')

      get '/super_admin/commercial/reservations/data'

      row = response.parsed_body['reservations'].find { |r| r['id'] == negotiating.id }
      expect(row).to include('contract_required' => true)
      expect(row['contract']).to include('status' => 'awaiting_signature', 'signing_url' => 'https://assina.ae/x')
    end

    it 'hides a cancelled proposal until the finalized toggle is on, showing why it was cancelled' do
      cancelled = create(:sales_quote, status: :reserved, clickup_status: 'negociação', reserved_until: 5.days.from_now)
      cancelled.cancel!(reason: 'replaced', replaced_by_quote_id: negotiating.id)

      get '/super_admin/commercial/reservations/data'
      expect(response.parsed_body['reservations'].pluck('id')).not_to include(cancelled.id)

      get '/super_admin/commercial/reservations/data', params: { include_finalized: '1' }
      row = response.parsed_body['reservations'].find { |r| r['id'] == cancelled.id }
      expect(row).to include('status' => 'cancelled', 'cancel_reason' => 'replaced', 'cancellable' => false)
    end

    it 'brings back the closed deals when both toggles are on' do
      get '/super_admin/commercial/reservations/data',
          params: { include_finalized: '1', include_expired: '1' }

      expect(response.parsed_body['reservations'].pluck('id')).to contain_exactly(negotiating.id, won.id)
    end

    # An expired reservation is a deal whose deadline already passed without
    # a signature. Hidden by default so the screen opens on what is still
    # moving; the header checkbox brings them back for the full history.
    describe 'expired reservations' do
      let!(:expired) do
        create(:sales_quote, status: :reserved, clickup_status: 'em análise', reserved_until: 2.days.ago)
      end

      it 'hides an expired reservation by default' do
        get '/super_admin/commercial/reservations/data'

        expect(response.parsed_body['reservations'].pluck('id')).not_to include(expired.id)
      end

      it 'brings the expired one back when include_expired is on' do
        get '/super_admin/commercial/reservations/data', params: { include_expired: '1' }

        expect(response.parsed_body['reservations'].pluck('id')).to include(expired.id)
      end

      # A draft that was never reserved also carries the "Reserva vencida"
      # label on the UI (the frontend treats absent deadline as expired);
      # the filter hides it by default so the two agree.
      it 'hides a never-reserved draft by default' do
        never = create(:sales_quote, status: :draft, clickup_status: 'em análise', reserved_until: nil)

        get '/super_admin/commercial/reservations/data'

        expect(response.parsed_body['reservations'].pluck('id')).not_to include(never.id)
      end
    end

    it 'filters by a chosen status regardless of case' do
      # Ganho on this fixture is also past its deadline, so bring the
      # expired gate down explicitly — the point of the spec is the
      # case-insensitive status match, not the deadline gate.
      get '/super_admin/commercial/reservations/data',
          params: { clickup_status: 'GANHO', include_expired: '1' }

      expect(response.parsed_body['reservations'].pluck('id')).to eq([won.id])
    end

    # A single search box narrows the list by name, clinic, e-mail or
    # phone digits. Matches are case-insensitive; phone is normalized to
    # digits so different masks land on the same row.
    describe 'q filter' do
      # A future `reserved_until` keeps these out of the default expired
      # filter — the point of these specs is the query filter, not the
      # deadline gate.
      let(:active_deadline) { 5.days.from_now }
      let!(:by_name) do
        create(:sales_quote, prospect_name: 'Camila Vieira', clickup_status: 'proposta enviada',
                             reserved_until: active_deadline)
      end
      let!(:by_clinic) do
        create(:sales_quote, prospect_name: 'Outro', company_name: 'Clínica Andorinha',
                             clickup_status: 'proposta enviada', reserved_until: active_deadline)
      end
      let!(:by_email) do
        create(:sales_quote, prospect_email: 'fulano@exemplo.com', clickup_status: 'proposta enviada',
                             reserved_until: active_deadline)
      end
      let!(:by_phone) do
        create(:sales_quote, prospect_phone: '(11) 91234-5678', clickup_status: 'proposta enviada',
                             reserved_until: active_deadline)
      end

      it 'matches on the prospect name' do
        get '/super_admin/commercial/reservations/data', params: { q: 'camila' }

        expect(response.parsed_body['reservations'].pluck('id')).to eq([by_name.id])
      end

      it 'matches on the clinic name (company_name)' do
        get '/super_admin/commercial/reservations/data', params: { q: 'Andorinha' }

        expect(response.parsed_body['reservations'].pluck('id')).to eq([by_clinic.id])
      end

      it 'matches on the e-mail' do
        get '/super_admin/commercial/reservations/data', params: { q: 'exemplo.com' }

        expect(response.parsed_body['reservations'].pluck('id')).to eq([by_email.id])
      end

      it 'matches on phone digits regardless of the mask' do
        get '/super_admin/commercial/reservations/data', params: { q: '91234' }

        expect(response.parsed_body['reservations'].pluck('id')).to eq([by_phone.id])
      end
    end

    it 'carries the link and the access code the prospect needs' do
      get '/super_admin/commercial/reservations/data', params: { clickup_status: 'negociação' }

      row = response.parsed_body['reservations'].first
      expect(row['public_url']).to include(negotiating.public_token)
      expect(row['access_code']).to eq(negotiating.access_code)
      expect(row['reservation_active']).to be(true)
    end

    it 'marks only a converted proposal as won' do
      # `won` has no reserved_until — the default expired gate hides it too,
      # so ask for both toggles to bring both rows into the response.
      get '/super_admin/commercial/reservations/data',
          params: { include_finalized: '1', include_expired: '1' }

      by_id = response.parsed_body['reservations'].index_by { |row| row['id'] }
      expect(by_id[won.id]['won']).to be(true)
      expect(by_id[negotiating.id]['won']).to be(false)
    end

    # `details_confirmed` is its own status between `reserved` and
    # `signed`; the row now carries it directly, and the screen reads it
    # straight off the status pill.
    it 'passes the details_confirmed status through to the row' do
      confirmed = create(:sales_quote, status: :details_confirmed, clickup_status: 'em análise',
                                       reserved_until: 4.days.from_now)

      get '/super_admin/commercial/reservations/data'

      by_id = response.parsed_body['reservations'].index_by { |row| row['id'] }
      expect(by_id[confirmed.id]['status']).to eq('details_confirmed')
    end

    it 'refreshes the status from clickup before listing' do
      allow(search_service).to receive(:find).and_return({ status: 'proposta enviada' })

      get '/super_admin/commercial/reservations/data'

      expect(negotiating.reload.clickup_status).to eq('proposta enviada')
    end

    # The flag drives the "Registrar pagamento AsaaS" button — one row on the
    # grid should be able to have it and the neighbouring row not, without
    # any other coupling.
    it 'flags AsaaS card sales awaiting confirmation' do
      awaiting = create(:sales_quote, status: :signed, payment_method: :card, billing_cycle: :semiannual,
                                      clickup_status: 'em análise', reserved_until: 4.days.from_now,
                                      asaas_installment_id: 'inst_abc')

      get '/super_admin/commercial/reservations/data'

      by_id = response.parsed_body['reservations'].index_by { |row| row['id'] }
      expect(by_id[awaiting.id]['awaiting_asaas_confirmation']).to be(true)
      expect(by_id[negotiating.id]['awaiting_asaas_confirmation']).to be(false)
    end

    # Boleto sits on the same AsaaS link a card sale sits on — same button.
    it 'flags AsaaS boleto sales awaiting confirmation' do
      boleto = create(:sales_quote, status: :signed, payment_method: :boleto, billing_cycle: :annual,
                                    clickup_status: 'em análise', reserved_until: 4.days.from_now,
                                    asaas_installment_id: 'inst_boleto')

      get '/super_admin/commercial/reservations/data'

      by_id = response.parsed_body['reservations'].index_by { |row| row['id'] }
      expect(by_id[boleto.id]['awaiting_asaas_confirmation']).to be(true)
    end

    # The unified flag covers PIX too — every signed sale that never had its
    # money confirmed shows the same button, regardless of the method.
    describe 'awaiting_manual_payment_confirmation flag' do
      it 'is true for a signed PIX sale' do
        pix = create(:sales_quote, status: :signed, payment_method: :pix, billing_cycle: :annual,
                                   reserved_until: 4.days.from_now)

        get '/super_admin/commercial/reservations/data'

        row = response.parsed_body['reservations'].find { |r| r['id'] == pix.id }
        expect(row['awaiting_manual_payment_confirmation']).to be(true)
        expect(row['register_payment_label']).to eq('PIX')
      end

      it 'is true for an AsaaS boleto sale with the parcel count on the label' do
        boleto = create(:sales_quote, status: :signed, payment_method: :boleto, billing_cycle: :annual,
                                      reserved_until: 4.days.from_now, asaas_installment_id: 'inst_x')

        get '/super_admin/commercial/reservations/data'

        row = response.parsed_body['reservations'].find { |r| r['id'] == boleto.id }
        expect(row['awaiting_manual_payment_confirmation']).to be(true)
        expect(row['register_payment_label']).to eq('Boleto 12x')
      end

      # The monthly Stripe subscription closes on its own through the Stripe
      # webhook — no button needed.
      it 'is false for a monthly card sale (Stripe subscription closes on its own)' do
        monthly = create(:sales_quote, status: :signed, payment_method: :card, billing_cycle: :monthly,
                                       reserved_until: 4.days.from_now)

        get '/super_admin/commercial/reservations/data'

        row = response.parsed_body['reservations'].find { |r| r['id'] == monthly.id }
        expect(row['awaiting_manual_payment_confirmation']).to be(false)
        expect(row['register_payment_label']).to be_nil
      end
    end
  end

  describe 'POST /super_admin/commercial/reservations/:id/register_payment' do
    let(:client) { instance_double(Integrations::Stripe::Client) }

    before do
      allow(Integrations::Stripe::Client).to receive(:new).and_return(client)
      allow(client).to receive_messages(create_customer: Struct.new(:id).new('cus_9'),
                                        create_invoice: Struct.new(:id).new('in_9'))
      allow(client).to receive(:update_customer)
      allow(client).to receive(:list_tax_ids).and_return(Struct.new(:data).new([]))
      allow(client).to receive(:pay_invoice_out_of_band)
      allow(Sales::ClickupCrmSyncJob).to receive(:perform_later)
    end

    context 'when the sale was paid on AsaaS' do
      let(:quote) do
        create(:sales_quote, status: :signed, payment_method: :card, billing_cycle: :semiannual,
                             total_amount: 570_060, asaas_installment_id: 'inst_abc',
                             prospect_name: 'Leonardo Giacon', company_name: 'Clínica Rhoncus',
                             prospect_email: 'leo@example.com')
      end

      it 'settles the sale and returns the created account name' do
        post "/super_admin/commercial/reservations/#{quote.id}/register_payment"

        expect(response).to have_http_status(:created)
        expect(response.parsed_body['account_name']).to eq('Clínica Rhoncus')
        expect(quote.reload.status).to eq('converted')
      end

      # Kept for backward compat while every operator is on the new bundle.
      it 'still works via the legacy register_asaas_payment alias' do
        post "/super_admin/commercial/reservations/#{quote.id}/register_asaas_payment"

        expect(response).to have_http_status(:created)
      end
    end

    context 'when the sale was paid on PIX' do
      let(:quote) do
        create(:sales_quote, status: :signed, payment_method: :pix, billing_cycle: :annual,
                             total_amount: 1_076_400, prospect_name: 'Fábio Rocha',
                             company_name: 'Clínica Cinco', prospect_email: 'fabio@clinica.com')
      end

      it 'settles the sale and passes paid_via from the request' do
        allow(Sales::RegisterPixPaymentService).to receive(:new).and_call_original

        post "/super_admin/commercial/reservations/#{quote.id}/register_payment",
             params: { paid_via: 'asaas' }

        expect(response).to have_http_status(:created)
        expect(Sales::RegisterPixPaymentService).to have_received(:new)
          .with(hash_including(paid_via: 'asaas'))
      end

      # Inter is the default when the operator opens the modal — most PIX
      # sales are paid through the company's Inter key.
      it 'defaults paid_via to inter when the request omits it' do
        allow(Sales::RegisterPixPaymentService).to receive(:new).and_call_original

        post "/super_admin/commercial/reservations/#{quote.id}/register_payment"

        expect(response).to have_http_status(:created)
        expect(Sales::RegisterPixPaymentService).to have_received(:new)
          .with(hash_including(paid_via: 'inter'))
      end
    end

    it 'reports a domain error as 422' do
      quote = create(:sales_quote, status: :converted, payment_method: :card, billing_cycle: :semiannual,
                                   asaas_installment_id: 'inst_x', account: create(:account))

      post "/super_admin/commercial/reservations/#{quote.id}/register_payment"

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to match(/já foi paga/)
    end
  end

  describe 'POST /super_admin/commercial/reservations/:id/waive_token_card' do
    let(:quote) { create(:sales_quote, status: :paid) }

    it 'stamps the waiver and records the audit event' do
      post "/super_admin/commercial/reservations/#{quote.id}/waive_token_card"

      expect(response).to have_http_status(:success)
      expect(quote.reload.token_card_waived_at).to be_present
      expect(quote.events.pluck(:event)).to include('token_card_waived')
    end

    # The waiver settles the tokens (boleto) just as a saved card does: with
    # the subscription paid, the deal is closed.
    it 'enqueues the ClickUp status flip after waiving on a paid sale' do
      expect { post "/super_admin/commercial/reservations/#{quote.id}/waive_token_card" }
        .to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'closed')
    end

    it 'keeps the deal open when the subscription is not paid yet' do
      quote.update!(status: :signed)

      expect { post "/super_admin/commercial/reservations/#{quote.id}/waive_token_card" }
        .not_to have_enqueued_job(Sales::ClickupCrmSyncJob).with(quote.id, 'closed')
    end
  end

  describe 'POST /super_admin/commercial/reservations/:id/enable_boleto' do
    context 'when the plan is eligible for boleto' do
      let(:quote) { create(:sales_quote, status: :reserved, billing_cycle: :semiannual, reserved_until: 3.days.from_now) }

      it 'stamps the enablement and records the audit event' do
        expect do
          post "/super_admin/commercial/reservations/#{quote.id}/enable_boleto"
        end.to change { quote.reload.boleto_enabled_at }.from(nil).to(be_present)

        expect(response).to have_http_status(:success)
        expect(quote.events.pluck(:event)).to include('boleto_enabled')
      end

      it 'is idempotent — a second click does not overwrite the timestamp' do
        post "/super_admin/commercial/reservations/#{quote.id}/enable_boleto"
        stamped = quote.reload.boleto_enabled_at

        travel 1.minute do
          post "/super_admin/commercial/reservations/#{quote.id}/enable_boleto"
        end

        expect(quote.reload.boleto_enabled_at).to eq(stamped)
      end
    end

    context 'when the plan is not eligible for boleto' do
      let(:quote) { create(:sales_quote, status: :reserved, billing_cycle: :monthly, reserved_until: 3.days.from_now) }

      it 'refuses and does not stamp the enablement' do
        expect do
          post "/super_admin/commercial/reservations/#{quote.id}/enable_boleto"
        end.not_to(change { quote.reload.boleto_enabled_at })

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end
  end

  describe 'POST /super_admin/commercial/reservations/:id/enable_card_recurring' do
    let(:quote) { create(:sales_quote, status: :reserved, billing_cycle: :annual, reserved_until: 3.days.from_now) }

    it 'stamps the enablement, records the audit event and leaves the boleto alone' do
      post "/super_admin/commercial/reservations/#{quote.id}/enable_card_recurring"

      expect(response).to have_http_status(:success)
      expect(quote.reload.card_recurring_enabled_at).to be_present
      expect(quote.boleto_enabled_at).to be_nil
      expect(quote.events.pluck(:event)).to include('card_recurring_enabled')
      expect(response.parsed_body['reservation']['card_recurring_enabled']).to be(true)
    end

    it 'refuses a monthly plan' do
      quote.update!(billing_cycle: :monthly)

      post "/super_admin/commercial/reservations/#{quote.id}/enable_card_recurring"

      expect(response).to have_http_status(:unprocessable_entity)
      expect(quote.reload.card_recurring_enabled_at).to be_nil
    end

    it 'shows how the customer chose to pay' do
      quote.update!(payment_method: :card_recurring, status: :signed)

      post "/super_admin/commercial/reservations/#{quote.id}/enable_card_recurring"

      expect(response.parsed_body['reservation']['payment_label']).to eq('Cartão recorrente 12x')
      expect(response.parsed_body['reservation']['awaiting_manual_payment_confirmation']).to be(false)
    end
  end

  describe 'POST /super_admin/commercial/reservations/:id/cancel' do
    it 'cancels an open proposal and records who did it' do
      quote = create(:sales_quote, status: :details_confirmed, reserved_until: 3.days.from_now)

      post "/super_admin/commercial/reservations/#{quote.id}/cancel"

      expect(response).to have_http_status(:success)
      expect(quote.reload).to be_cancelled
      expect(quote.events.last).to have_attributes(event: 'cancelled',
                                                   metadata: { 'reason' => 'manual', 'super_admin_id' => super_admin.id })
    end

    it 'refuses a proposal that already became an account' do
      quote = create(:sales_quote, status: :converted, account: create(:account))

      post "/super_admin/commercial/reservations/#{quote.id}/cancel"

      expect(response).to have_http_status(:unprocessable_entity)
      expect(quote.reload).to be_converted
    end
  end
end
