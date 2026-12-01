require 'rails_helper'

RSpec.describe 'Funnel API', type: :request do
  let(:account) { create(:account, funnel_enabled: true) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  # Auto-assignment off keeps the seed lean — the pagination test builds
  # a few dozen conversations, which would otherwise fan out to Redis
  # round-robin work that has nothing to do with the funnel endpoint.
  let(:inbox) { create(:inbox, account: account, enable_auto_assignment: false) }

  let!(:novo) { create(:funnel_stage, name: 'Novo Contato', position: 1) }
  let!(:qualificacao) { create(:funnel_stage, name: 'Em Qualificação', position: 2) }
  let!(:perdido) { create(:funnel_stage, name: 'Perdido', position: 3, requires_loss_reason: true, closed: true) }

  before { create(:inbox_member, user: admin, inbox: inbox) }

  describe 'GET /api/v1/accounts/:account_id/funnel' do
    it 'caps the number of cards per stage on first load and reports the total' do
      30.times { create(:conversation, account: account, inbox: inbox, funnel_stage: novo) }
      5.times { create(:conversation, account: account, inbox: inbox, funnel_stage: qualificacao) }

      get "/api/v1/accounts/#{account.id}/funnel?per_page=10",
          headers: admin.create_new_auth_token,
          as: :json

      expect(response).to have_http_status(:success)
      stages = response.parsed_body.dig('payload', 'stages')
      novo_stage = stages.find { |s| s['id'] == novo.id }
      qual_stage = stages.find { |s| s['id'] == qualificacao.id }

      expect(novo_stage['conversations'].size).to eq(10)
      expect(novo_stage['count']).to eq(30)
      expect(novo_stage['has_more']).to be true

      expect(qual_stage['conversations'].size).to eq(5)
      expect(qual_stage['count']).to eq(5)
      expect(qual_stage['has_more']).to be false
    end

    # The board rendered thousands of cards for accounts with a busy pipeline.
    # `label_list` (acts-as-taggable) and the loss-reason lookup used to fire
    # a query per card — this test locks in the batched shape so the render
    # runs a constant number of queries regardless of card count.
    it 'renders many cards without an N+1' do
      3.times { create(:conversation, account: account, inbox: inbox, funnel_stage: novo) }
      base = query_count do
        get "/api/v1/accounts/#{account.id}/funnel",
            headers: admin.create_new_auth_token,
            as: :json
      end

      12.times do
        conversation = create(:conversation, account: account, inbox: inbox, funnel_stage: novo)
        create(:appointment, account: account, conversation: conversation, scheduled_for: 1.day.from_now)
      end
      grown = query_count do
        get "/api/v1/accounts/#{account.id}/funnel",
            headers: admin.create_new_auth_token,
            as: :json
      end

      # 12 extra cards must not cost 12 extra queries — allow a small slack
      # for the paginated fetch, but a per-card N+1 would be dozens more.
      expect(grown - base).to be < 5
    end

    it 'ships the batched loss_reason on a card that landed in a requires_loss_reason stage' do
      lost = create(:conversation, account: account, inbox: inbox, funnel_stage: perdido)
      loss_reason = create(:loss_reason, name: 'Sem interesse')
      create(:funnel_stage_change,
             account: account, conversation_id: lost.id, inbox: inbox, contact: lost.contact,
             previous_stage: 'Novo Contato', new_stage: 'Perdido', loss_reason: loss_reason,
             created_at: 1.hour.ago)

      get "/api/v1/accounts/#{account.id}/funnel",
          headers: admin.create_new_auth_token,
          as: :json

      perdido_payload = response.parsed_body.dig('payload', 'stages').find { |s| s['id'] == perdido.id }
      card = perdido_payload['conversations'].first
      expect(card['loss_reason']).to include('id' => loss_reason.id, 'name' => 'Sem interesse')
    end

    it 'ships the next open appointment and the open count on the card' do
      conversation = create(:conversation, account: account, inbox: inbox, funnel_stage: novo)
      create(:appointment, account: account, conversation: conversation, external_id: 'later', scheduled_for: 5.days.from_now)
      create(:appointment, account: account, conversation: conversation, external_id: 'next', scheduled_for: 2.days.from_now,
                           professional_name: 'Dra. Ana', procedure_name: 'Avaliação', status: :confirmed)
      create(:appointment, account: account, conversation: conversation, external_id: 'done', scheduled_for: 1.day.from_now, status: :attended)
      bare = create(:conversation, account: account, inbox: inbox, funnel_stage: novo)

      get "/api/v1/accounts/#{account.id}/funnel", headers: admin.create_new_auth_token, as: :json

      cards = response.parsed_body.dig('payload', 'stages').find { |s| s['id'] == novo.id }['conversations'].index_by { |c| c['id'] }
      expect(cards[conversation.display_id]['next_appointment']).to include(
        'status' => 'confirmed', 'professional_name' => 'Dra. Ana', 'procedure_name' => 'Avaliação'
      )
      expect(cards[conversation.display_id]['open_appointments_count']).to eq(2)
      expect(cards[bare.display_id]).to include('next_appointment' => nil, 'open_appointments_count' => 0)
    end

    it 'ships the value of each card and the column totals when the account calculates revenue' do
      account.update!(average_ticket: 300, revenue_tracking_enabled: true, revenue_estimate_enabled: true)
      agendado = create(:funnel_stage, name: 'Agendado', position: 4)
      booked = create(:conversation, account: account, inbox: inbox, funnel_stage: agendado)
      create(:appointment, account: account, conversation: booked, scheduled_for: 1.day.from_now, expected_amount_cents: 120_000)
      unvalued = create(:conversation, account: account, inbox: inbox, funnel_stage: agendado)
      create(:conversation, account: account, inbox: inbox, funnel_stage: novo)

      get "/api/v1/accounts/#{account.id}/funnel", headers: admin.create_new_auth_token, as: :json

      stages = response.parsed_body.dig('payload', 'stages').index_by { |s| s['id'] }
      expect(stages.transform_values { |s| s['amount_cents'] }).to include(agendado.id => 150_000, novo.id => 30_000, qualificacao.id => nil)
      cards = stages[agendado.id]['conversations'].index_by { |c| c['id'] }
      expect(cards[booked.display_id]['value']).to eq('amount_cents' => 120_000, 'kind' => 'expected', 'expected_cents' => 120_000)
      expect(cards[unvalued.display_id]['value']).to eq('amount_cents' => 30_000, 'kind' => 'estimated', 'expected_cents' => nil)
    end

    it 'ships no value when the account does not calculate revenue' do
      create(:conversation, account: account, inbox: inbox, funnel_stage: novo)

      get "/api/v1/accounts/#{account.id}/funnel", headers: admin.create_new_auth_token, as: :json

      stage = response.parsed_body.dig('payload', 'stages').find { |s| s['id'] == novo.id }
      expect(stage['amount_cents']).to be_nil
      expect(stage['conversations'].first['value']).to be_nil
    end

    it 'hides the appointment of a lead in a closed stage' do
      lost = create(:conversation, account: account, inbox: inbox, funnel_stage: perdido)
      create(:appointment, account: account, conversation: lost, scheduled_for: 1.day.from_now)

      get "/api/v1/accounts/#{account.id}/funnel", headers: admin.create_new_auth_token, as: :json

      card = response.parsed_body.dig('payload', 'stages').find { |s| s['id'] == perdido.id }['conversations'].first
      expect(card).to include('next_appointment' => nil, 'open_appointments_count' => 0)
    end

    it 'drops resolved conversations when hide_resolved is set' do
      open_conversation = create(:conversation, account: account, inbox: inbox, funnel_stage: novo)
      create(:conversation, account: account, inbox: inbox, funnel_stage: novo, status: :resolved)

      get "/api/v1/accounts/#{account.id}/funnel?hide_resolved=true",
          headers: admin.create_new_auth_token,
          as: :json

      novo_stage = response.parsed_body.dig('payload', 'stages').find { |s| s['id'] == novo.id }
      expect(novo_stage['count']).to eq(1)
      expect(novo_stage['conversations'].pluck('id')).to eq([open_conversation.display_id])
    end
  end

  describe 'label filter' do
    it 'keeps only the conversations carrying the selected label, in board and column paging' do
      tagged = create(:conversation, account: account, inbox: inbox, funnel_stage: novo)
      tagged.update!(label_list: ['implante'])
      create(:conversation, account: account, inbox: inbox, funnel_stage: novo).update!(label_list: ['ortodontia'])
      create(:conversation, account: account, inbox: inbox, funnel_stage: novo)

      get "/api/v1/accounts/#{account.id}/funnel?label=implante", headers: admin.create_new_auth_token, as: :json

      novo_stage = response.parsed_body.dig('payload', 'stages').find { |s| s['id'] == novo.id }
      expect(novo_stage['count']).to eq(1)
      expect(novo_stage['conversations'].pluck('id')).to eq([tagged.display_id])

      get "/api/v1/accounts/#{account.id}/funnel/stages/#{novo.id}/conversations?label=implante",
          headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body.dig('payload', 'conversations').pluck('id')).to eq([tagged.display_id])
    end
  end

  describe 'POST /api/v1/accounts/:account_id/funnel/move with appointment data' do
    let!(:agendado) { create(:funnel_stage, name: 'Agendado', position: 4) }
    let(:conversation) { create(:conversation, account: account, inbox: inbox, funnel_stage: novo) }

    it 'moves the lead and records the appointment in one call' do
      post "/api/v1/accounts/#{account.id}/funnel/move",
           params: { conversation_id: conversation.display_id, stage: 'Agendado',
                     appointment: { external_id: 'ag_789', scheduled_for: '2026-11-12T14:30:00-03:00',
                                    professional: { id: 'prof_12', name: 'Dra. Ana' } } },
           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(conversation.reload.funnel_stage).to eq(agendado)
      expect(conversation.appointments.sole).to have_attributes(external_id: 'ag_789', status: 'scheduled', professional_name: 'Dra. Ana')
    end

    it 'keeps the lead in place when the appointment block is rejected' do
      2.times { |i| create(:appointment, account: account, conversation: conversation, external_id: "ag_#{i}") }

      post "/api/v1/accounts/#{account.id}/funnel/move",
           params: { conversation_id: conversation.display_id, stage: 'Agendado', appointment: { scheduled_for: '2026-11-12T14:30:00-03:00' } },
           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(conversation.reload.funnel_stage).to eq(novo)
    end

    it 'moves without blocks exactly as before' do
      post "/api/v1/accounts/#{account.id}/funnel/move",
           params: { conversation_id: conversation.display_id, stage: 'Agendado' },
           headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(conversation.appointments).to be_empty
    end

    # What the n8n attendance sweep sends from the ERP answer.
    context 'with the attendance sweep' do
      let(:erp) { create(:erp_source) }
      let!(:booking) do
        create(:appointment, account: account, conversation: conversation, erp_source: erp,
                             external_id: 'ag_1', scheduled_for: 2.hours.ago, status: :confirmed)
      end

      it 'marks the booking attended with its procedures when the lead moves to Comparecimento' do
        comparecimento = create(:funnel_stage, name: 'Comparecimento (ganho)', position: 5)

        post "/api/v1/accounts/#{account.id}/funnel/move",
             params: { conversation_id: conversation.display_id, stage: 'Comparecimento (ganho)', source: 'erp',
                       attendance: { source_id: erp.id, external_id: 'ag_1', attended_at: 1.hour.ago.iso8601,
                                     procedures: [{ name: 'Consulta', amount_paid: 350 }] } },
             headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:success)
        expect(conversation.reload.funnel_stage).to eq(comparecimento)
        expect(booking.reload.status).to eq('attended')
        expect(booking.procedures.map { |p| [p.procedure_name, p.amount_paid_cents] }).to eq([['Consulta', 35_000]])
      end

      it 'marks the booking no_show when the lead moves to No-Show' do
        create(:funnel_stage, name: 'No-Show', position: 6)

        post "/api/v1/accounts/#{account.id}/funnel/move",
             params: { conversation_id: conversation.display_id, stage: 'No-Show', source: 'erp',
                       appointment: { source_id: erp.id, external_id: 'ag_1', status: 'no_show' } },
             headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:success)
        expect(booking.reload.status).to eq('no_show')
      end
    end
  end

  describe 'inbox permissions' do
    let(:agent) { create(:user, account: account, role: :agent) }
    let(:other_inbox) { create(:inbox, account: account, enable_auto_assignment: false) }
    let!(:own_conversation) { create(:conversation, account: account, inbox: inbox, funnel_stage: novo) }
    let!(:other_conversation) { create(:conversation, account: account, inbox: other_inbox, funnel_stage: novo) }

    before { create(:inbox_member, user: agent, inbox: inbox) }

    it 'shows an agent only the conversations of their inboxes' do
      get "/api/v1/accounts/#{account.id}/funnel", headers: agent.create_new_auth_token, as: :json

      ids = response.parsed_body.dig('payload', 'stages').flat_map { |stage| stage['conversations'].pluck('id') }
      expect(ids).to contain_exactly(own_conversation.display_id)
    end

    it 'does not let an agent move a conversation of an inbox they are not in' do
      post "/api/v1/accounts/#{account.id}/funnel/move",
           params: { conversation_id: other_conversation.display_id, funnel_stage_id: qualificacao.id },
           headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:not_found)
      expect(other_conversation.reload.funnel_stage_id).to eq(novo.id)
    end

    it 'lets an agent move a conversation of their own inbox' do
      post "/api/v1/accounts/#{account.id}/funnel/move",
           params: { conversation_id: own_conversation.display_id, funnel_stage_id: qualificacao.id },
           headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(own_conversation.reload.funnel_stage_id).to eq(qualificacao.id)
    end

    it 'keeps every conversation visible to an administrator' do
      get "/api/v1/accounts/#{account.id}/funnel", headers: admin.create_new_auth_token, as: :json

      ids = response.parsed_body.dig('payload', 'stages').flat_map { |stage| stage['conversations'].pluck('id') }
      expect(ids).to include(own_conversation.display_id, other_conversation.display_id)
    end
  end

  describe 'GET /api/v1/accounts/:account_id/funnel/stages/:stage_id/conversations' do
    it 'brings the next page of a single column' do
      30.times { create(:conversation, account: account, inbox: inbox, funnel_stage: novo) }

      get "/api/v1/accounts/#{account.id}/funnel/stages/#{novo.id}/conversations?page=2&per_page=10",
          headers: admin.create_new_auth_token,
          as: :json

      expect(response).to have_http_status(:success)
      body = response.parsed_body['payload']
      expect(body['stage_id']).to eq(novo.id)
      expect(body['conversations'].size).to eq(10)
      expect(body['meta']).to include('current_page' => 2, 'per_page' => 10, 'total' => 30, 'has_more' => true)
    end

    it 'reports the final page with has_more false' do
      12.times { create(:conversation, account: account, inbox: inbox, funnel_stage: novo) }

      get "/api/v1/accounts/#{account.id}/funnel/stages/#{novo.id}/conversations?page=2&per_page=10",
          headers: admin.create_new_auth_token,
          as: :json

      body = response.parsed_body['payload']
      expect(body['conversations'].size).to eq(2)
      expect(body['meta']).to include('has_more' => false, 'total' => 12)
    end
  end

  def query_count(&)
    count = 0
    counter = ->(*, payload) { count += 1 unless payload[:name] == 'SCHEMA' || payload[:sql] =~ /BEGIN|COMMIT|SAVEPOINT|RELEASE/ }
    ActiveSupport::Notifications.subscribed(counter, 'sql.active_record', &)
    count
  end
end
