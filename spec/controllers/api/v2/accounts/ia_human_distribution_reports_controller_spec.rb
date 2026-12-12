require 'rails_helper'

RSpec.describe 'IA Human Distribution Reports API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent_user) { create(:user, account: account, name: 'Agente') }
  let(:inbox) { create(:inbox, account: account, name: 'WhatsApp Auris') }
  let(:team) { create(:team, account: account, name: 'Leger') }
  let(:ia_user) { create(:user, account: account, name: 'IA | Auris') }
  let(:reference_time) { Time.zone.local(2026, 6, 8, 14, 30) }
  let(:range_from) { (reference_time - 1.hour).to_i }
  let(:range_to) { (reference_time + 1.hour).to_i }

  let(:conv_success) { create(:conversation, account: account, inbox: inbox) }
  let(:conv_offline) { create(:conversation, account: account, inbox: inbox) }
  let(:conv_no_online) { create(:conversation, account: account, inbox: inbox) }

  before do
    create(:team_member, team: team, user: agent_user)

    # via_team — assigned agent IS in the online_user_ids set
    create(:ai_assignment_attempt,
           conversation: conv_success, account: account, team: team,
           agent_assigned: agent_user, triggered_by: ia_user,
           online_user_ids: [agent_user.id],
           created_at: reference_time)

    # assigned_via_team_offline — agent assigned but NOT in the snapshot
    create(:ai_assignment_attempt,
           conversation: conv_offline, account: account, team: team,
           agent_assigned: agent_user, triggered_by: ia_user,
           online_user_ids: [],
           created_at: reference_time + 1.minute)

    # failed_no_online — no agent assigned, empty snapshot
    create(:ai_assignment_attempt,
           conversation: conv_no_online, account: account, team: team,
           agent_assigned: nil, triggered_by: ia_user,
           online_user_ids: [],
           created_at: reference_time + 2.minutes)
  end

  describe 'GET /api/v2/accounts/{account.id}/ia_human_distribution_reports' do
    context 'without authentication' do
      it 'returns unauthorized' do
        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to }
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'with non-privileged user' do
      let(:agent_role_user) { create(:user, account: account, role: :agent) }

      it 'is forbidden for plain agents' do
        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to },
            headers: agent_role_user.create_new_auth_token
        expect(response).to have_http_status(:unauthorized)
      end
    end

    context 'with admin user' do
      it 'returns rows + totals' do
        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to },
            headers: admin.create_new_auth_token

        expect(response).to have_http_status(:success)
        body = response.parsed_body
        expect(body['rows'].length).to eq(3)
        expect(body['totals']).to include(
          'total' => 3,
          'assigned_via_team' => 1,
          'assigned_via_team_offline' => 1,
          'failed_no_online' => 1
        )
      end

      it 'tags via-team rows with the team and agent ids' do
        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to },
            headers: admin.create_new_auth_token

        row = response.parsed_body['rows'].find { |r| r['status_tag'] == 'assigned_via_team' }
        expect(row['team_id']).to eq(team.id)
        expect(row['agent_id']).to eq(agent_user.id)
        expect(row['status_text']).to eq('atribuído via time')
        expect(row['inbox_name']).to eq(inbox.name)
      end

      # The new audit signal the report didn't have before: an agent was
      # assigned by the IA, but nobody from the team was actually online
      # at that moment. Surfaces a likely bug in the IA assignment
      # logic — the conversation is going to a dead end.
      it 'flags via-team assignments where the assigned agent was offline' do
        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to },
            headers: admin.create_new_auth_token

        row = response.parsed_body['rows'].find { |r| r['conversation_id'] == conv_offline.display_id }
        expect(row['status_tag']).to eq('assigned_via_team_offline')
        expect(row['status_text']).to eq('atribuído via time (agente offline)')
      end

      it 'flags failed_no_online when no one in the team had a heartbeat' do
        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to },
            headers: admin.create_new_auth_token

        row = response.parsed_body['rows'].find { |r| r['conversation_id'] == conv_no_online.display_id }
        expect(row['status_tag']).to eq('failed_no_online')
      end

      # Regression: the report used to emit `messages.conversation_id`
      # (the global FK) which produced broken `/conversations/<id>` links
      # in the dashboard. The dashboard URL uses the per-account
      # sequential `display_id`.
      it 'returns the conversation display_id, not the global conversations.id, on every row' do
        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to },
            headers: admin.create_new_auth_token

        rows = response.parsed_body['rows']
        expected = [conv_success, conv_offline, conv_no_online].map(&:display_id).sort
        actual = rows.map { |r| r['conversation_id'] }.sort
        expect(actual).to eq(expected)
      end

      it 'filters by reason and returns it on each row' do
        schedule_conv = create(:conversation, account: account, inbox: inbox)
        create(:ai_assignment_attempt,
               conversation: schedule_conv, account: account, team: team,
               agent_assigned: agent_user, triggered_by: ia_user, reason: :schedule,
               online_user_ids: [agent_user.id], created_at: reference_time + 3.minutes)

        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to, reason: 'schedule' },
            headers: admin.create_new_auth_token

        rows = response.parsed_body['rows']
        expect(rows.length).to eq(1)
        expect(rows.first).to include('conversation_id' => schedule_conv.display_id, 'reason' => 'schedule')
      end

      it 'filters by inbox_id' do
        other_inbox = create(:inbox, account: account, name: 'Outra inbox')
        other_conv = create(:conversation, account: account, inbox: other_inbox)
        create(:ai_assignment_attempt,
               conversation: other_conv, account: account, team: team,
               agent_assigned: agent_user, triggered_by: ia_user,
               online_user_ids: [agent_user.id],
               created_at: reference_time + 3.minutes)

        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to, inbox_id: other_inbox.id },
            headers: admin.create_new_auth_token

        body = response.parsed_body
        expect(body['rows'].length).to eq(1)
        expect(body['rows'].first['inbox_id']).to eq(other_inbox.id)
      end

      context 'when filtering by lead creation date' do
        let(:lead_created_at) { reference_time - 2.days }
        let(:lead_range) { { from: (lead_created_at - 1.hour).to_i, to: (lead_created_at + 1.hour).to_i } }

        before do
          old_lead = create(:conversation, account: account, inbox: inbox, created_at: lead_created_at)
          create(:ai_assignment_attempt,
                 conversation: old_lead, account: account, team: team,
                 agent_assigned: agent_user, triggered_by: ia_user,
                 online_user_ids: [agent_user.id],
                 created_at: reference_time)
        end

        it 'lists the handovers of the leads created in the range, whenever they happened' do
          get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
              params: lead_range.merge(date_basis: 'lead_created'),
              headers: admin.create_new_auth_token

          rows = response.parsed_body['rows']
          expect(rows.length).to eq(1)
          expect(rows.first['lead_created_label']).to eq(lead_created_at.in_time_zone('America/Sao_Paulo').strftime('%d/%m/%Y %H:%M:%S'))
        end

        it 'counts every lead created in the range, handed over or not' do
          create(:conversation, account: account, inbox: inbox, created_at: lead_created_at + 10.minutes)

          get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
              params: lead_range.merge(date_basis: 'lead_created'),
              headers: admin.create_new_auth_token

          totals = response.parsed_body['totals']
          expect(totals['leads_created']).to eq(2)
          expect(totals['total']).to eq(1)
        end

        it 'lists the newest lead first' do
          newer_lead = create(:conversation, account: account, inbox: inbox, created_at: lead_created_at + 30.minutes)
          create(:ai_assignment_attempt,
                 conversation: newer_lead, account: account, team: team,
                 agent_assigned: nil, triggered_by: ia_user, online_user_ids: [],
                 created_at: reference_time - 1.day)

          get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
              params: lead_range.merge(date_basis: 'lead_created'),
              headers: admin.create_new_auth_token

          expect(response.parsed_body['rows'].first['conversation_id']).to eq(newer_lead.display_id)
        end

        it 'keeps filtering by the transfer date by default' do
          get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
              params: lead_range,
              headers: admin.create_new_auth_token

          expect(response.parsed_body['rows']).to be_empty
          expect(response.parsed_body['totals']).not_to have_key('leads_created')
        end
      end

      it 'lists the newest handover first' do
        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to },
            headers: admin.create_new_auth_token

        expect(response.parsed_body['rows'].pluck('conversation_id'))
          .to eq([conv_no_online, conv_offline, conv_success].map(&:display_id))
      end

      it 'returns the whole requested period, however long' do
        old_conv = create(:conversation, account: account, inbox: inbox)
        create(:ai_assignment_attempt,
               conversation: old_conv, account: account, team: team,
               agent_assigned: nil, triggered_by: ia_user, online_user_ids: [],
               created_at: reference_time - 25.days)

        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: (reference_time - 30.days).to_i, to: range_to },
            headers: admin.create_new_auth_token

        expect(response.parsed_body['totals']['total']).to eq(4)
      end

      it 'pages the rows while the cards count the whole period' do
        stub_const('Api::V2::Accounts::IaHumanDistributionReportsController::PER_PAGE', 2)

        get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
            params: { from: range_from, to: range_to, page: 2 },
            headers: admin.create_new_auth_token

        body = response.parsed_body
        expect(body['rows'].pluck('conversation_id')).to eq([conv_success.display_id])
        expect(body['meta']).to include('current_page' => 2, 'per_page' => 2, 'total_count' => 3)
        expect(body['totals']).to include('total' => 3, 'assigned_via_team' => 1, 'assigned_via_team_offline' => 1,
                                          'failed_no_online' => 1, 'failed_with_online' => 0)
      end

      context 'with the new filters, cards and sorting' do
        let(:other_team) { create(:team, account: account, name: 'Comercial') }
        let(:conv_other_team) { create(:conversation, account: account, inbox: inbox) }

        before do
          create(:ai_assignment_attempt,
                 conversation: conv_other_team, account: account, team: other_team,
                 agent_assigned: nil, triggered_by: ia_user, online_user_ids: [agent_user.id],
                 created_at: reference_time + 3.minutes)
          create(:message, conversation: conv_success, account: account, inbox: inbox, message_type: :outgoing,
                           sender: agent_user, created_at: reference_time + 10.minutes)
          create(:message, conversation: conv_offline, account: account, inbox: inbox, message_type: :outgoing,
                           sender: agent_user, created_at: reference_time + 41.minutes)
        end

        def url
          "/api/v2/accounts/#{account.id}/ia_human_distribution_reports"
        end

        def fetch(extra = {})
          get url, params: { from: range_from, to: range_to }.merge(extra), headers: admin.create_new_auth_token
          response.parsed_body
        end

        it 'filters by team, and the cards follow it' do
          body = fetch(team_id: other_team.id)

          expect(body['rows'].pluck('conversation_id')).to eq([conv_other_team.display_id])
          expect(body['totals']).to include('total' => 1, 'failed_with_online' => 1)
        end

        it 'filters by assigned agent and by "no agent"' do
          expect(fetch(agent_id: agent_user.id)['rows'].pluck('conversation_id'))
            .to contain_exactly(conv_success.display_id, conv_offline.display_id)
          expect(fetch(agent_id: 'none')['rows'].pluck('conversation_id'))
            .to contain_exactly(conv_no_online.display_id, conv_other_team.display_id)
        end

        it 'filters the list by first reply without changing the cards' do
          body = fetch(first_reply: 'unanswered')

          expect(body['rows'].pluck('conversation_id')).to contain_exactly(conv_no_online.display_id, conv_other_team.display_id)
          expect(body['meta']['total_count']).to eq(2)
          expect(body['totals']).to include('total' => 4, 'without_human_reply' => 2)
          expect(fetch(first_reply: 'replied')['rows'].length).to eq(2)
        end

        it 'filters the list by the clicked card while the cards keep the totals' do
          body = fetch(status_tag: 'failed_with_online')

          expect(body['rows'].pluck('conversation_id')).to eq([conv_other_team.display_id])
          expect(body['meta']['total_count']).to eq(1)
          expect(body['totals']).to include('total' => 4, 'assigned_via_team' => 1, 'failed_with_online' => 1, 'failed_no_online' => 1)
        end

        it 'counts apart the handovers nobody in the inbox could get' do
          conv_not_eligible = create(:conversation, account: account, inbox: inbox)
          create(:ai_assignment_attempt,
                 conversation: conv_not_eligible, account: account, team: team, agent_assigned: nil,
                 triggered_by: ia_user, online_user_ids: [agent_user.id], eligible_user_ids: [],
                 created_at: reference_time + 4.minutes)

          body = fetch(status_tag: 'failed_not_eligible')

          expect(body['rows'].pluck('conversation_id')).to eq([conv_not_eligible.display_id])
          expect(body['rows'].first['status_text']).to eq('não conseguiu atribuir - ninguém apto na caixa')
          expect(body['totals']).to include('total' => 5, 'failed_with_online' => 1, 'failed_not_eligible' => 1)
          expect(fetch(sort: 'status', direction: 'asc')['rows'].pluck('status_tag'))
            .to eq(%w[assigned_via_team assigned_via_team_offline failed_with_online failed_not_eligible failed_no_online])
        end

        it 'sorts by first reply, unanswered first from the longest waiting, then the slowest answered' do
          ids = fetch(sort: 'first_reply', direction: 'desc')['rows'].pluck('conversation_id')
          expect(ids).to eq([conv_no_online, conv_other_team, conv_offline, conv_success].map(&:display_id))

          ids = fetch(sort: 'first_reply', direction: 'asc')['rows'].pluck('conversation_id')
          expect(ids).to eq([conv_success, conv_offline, conv_other_team, conv_no_online].map(&:display_id))
        end

        it 'sorts by team, agent, inbox and status across the whole period' do
          expect(fetch(sort: 'team', direction: 'asc')['rows'].first['conversation_id']).to eq(conv_other_team.display_id)
          expect(fetch(sort: 'agent', direction: 'asc')['rows'].first(2).pluck('agent_name')).to eq(%w[Agente Agente])
          expect(fetch(sort: 'inbox', direction: 'asc')['rows'].length).to eq(4)
          expect(fetch(sort: 'status', direction: 'asc')['rows'].pluck('status_tag'))
            .to eq(%w[assigned_via_team assigned_via_team_offline failed_with_online failed_no_online])
          expect(fetch(sort: 'conversation', direction: 'asc')['rows'].pluck('conversation_id'))
            .to eq([conv_success, conv_offline, conv_no_online, conv_other_team].map(&:display_id).sort)
        end

        it 'falls back to the newest handover first on an unknown sort' do
          ids = fetch(sort: 'drop table', direction: 'sideways')['rows'].pluck('conversation_id')
          expect(ids).to eq([conv_other_team, conv_no_online, conv_offline, conv_success].map(&:display_id))
        end

        it 'exports the filtered, sorted list as CSV' do
          get "#{url}.csv", params: { from: range_from, to: range_to, agent_id: agent_user.id, sort: 'first_reply', direction: 'desc' },
                            headers: admin.create_new_auth_token

          expect(response.media_type).to eq('text/csv')
          csv = CSV.parse(response.body)
          expect(csv.first).to eq(['Data/hora transferência', 'Lead criado', 'Conversa', 'Caixa', 'Time', 'Agente', 'Ativos no time',
                                   '1ª resposta humana (min)', 'Respondido por', 'Status', 'Motivo'])
          expect(csv.drop(1).map { |row| [row[2], row[7], row[8]] })
            .to eq([[conv_offline.display_id.to_s, '40', 'Agente'], [conv_success.display_id.to_s, '10', 'Agente']])
        end

        it 'distributes per assigned agent and per hour in Brasília time, with a "no agent" line' do
          get "#{url}/distribution", params: { from: range_from, to: range_to }, headers: admin.create_new_auth_token

          body = response.parsed_body
          expect(body['rows'].length).to eq(2)
          expect(body['rows'].first).to include('agent_id' => agent_user.id, 'agent_name' => 'Agente', 'received' => 2,
                                                'without_human_reply' => 0, 'avg_first_reply_seconds' => 25 * 60,
                                                'hours' => { '11' => 2 })
          expect(body['rows'].last).to include('agent_id' => nil, 'received' => 2, 'without_human_reply' => 2,
                                               'avg_first_reply_seconds' => nil)
          expect(body['total']).to include('received' => 4, 'without_human_reply' => 2)
          expect(body['hours']).to eq([11])
        end

        it 'distributes following the filters and the clicked card' do
          get "#{url}/distribution", params: { from: range_from, to: range_to, status_tag: 'failed_no_online' },
                                     headers: admin.create_new_auth_token

          expect(response.parsed_body['total']['received']).to eq(1)
        end

        it 'exports the distribution as CSV' do
          get "#{url}/distribution.csv", params: { from: range_from, to: range_to }, headers: admin.create_new_auth_token

          csv = CSV.parse(response.body)
          expect(csv.first).to eq(['Atendente', 'Recebidos', 'Do total (%)', 'Sem resposta humana', 'Tempo médio 1ª resposta (min)', '11h'])
          expect(csv.drop(1)).to eq([%w[Agente 2 50 0 25 2], ['Sem agente', '2', '50', '2', nil, '2'], ['Total', '4', '100', '2', '25', '4']])
        end
      end

      context 'with the first human reply after the handover' do
        before do
          # The IA writes as a regular user: its message must not count.
          create(:message, conversation: conv_success, account: account, inbox: inbox, message_type: :outgoing,
                           sender: ia_user, created_at: reference_time + 5.minutes)
          create(:message, conversation: conv_success, account: account, inbox: inbox, message_type: :outgoing,
                           private: true, sender: agent_user, created_at: reference_time + 10.minutes)
          create(:message, conversation: conv_success, account: account, inbox: inbox, message_type: :outgoing,
                           sender: agent_user, created_at: reference_time + 94.minutes)
          create(:message, conversation: conv_offline, account: account, inbox: inbox, message_type: :outgoing,
                           sender: agent_user, created_at: reference_time + 31.minutes)
        end

        it 'shows on each row how long until a human answered, and who' do
          get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
              params: { from: range_from, to: range_to },
              headers: admin.create_new_auth_token

          rows = response.parsed_body['rows'].index_by { |row| row['conversation_id'] }
          expect(rows[conv_success.display_id]).to include('first_reply_seconds' => 94 * 60, 'first_reply_by' => 'Agente')
          expect(rows[conv_no_online.display_id]).to include('first_reply_seconds' => nil)
        end

        it 'averages the answered handovers only and counts the unanswered apart' do
          get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
              params: { from: range_from, to: range_to },
              headers: admin.create_new_auth_token

          # (94 min + 30 min) / 2 — the offline handover was 1 minute later
          expect(response.parsed_body['totals']).to include('avg_first_reply_seconds' => 62 * 60, 'without_human_reply' => 1)
        end

        it 'counts a reply typed on the connected WhatsApp phone as human' do
          create(:message, :bot_message, conversation: conv_no_online, account: account, inbox: inbox,
                                         content_attributes: { external_sender_name: 'WhatsApp' }, created_at: reference_time + 20.minutes)

          get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
              params: { from: range_from, to: range_to },
              headers: admin.create_new_auth_token

          rows = response.parsed_body['rows'].index_by { |row| row['conversation_id'] }
          expect(rows[conv_no_online.display_id]).to include('first_reply_seconds' => 18 * 60, 'first_reply_by' => nil)
          expect(response.parsed_body['totals']).to include('without_human_reply' => 0)
        end

        it 'does not count a reaction as a reply' do
          create(:message, conversation: conv_no_online, account: account, inbox: inbox, message_type: :outgoing,
                           sender: agent_user, content_attributes: { is_reaction: true }, created_at: reference_time + 20.minutes)

          get "/api/v2/accounts/#{account.id}/ia_human_distribution_reports",
              params: { from: range_from, to: range_to },
              headers: admin.create_new_auth_token

          rows = response.parsed_body['rows'].index_by { |row| row['conversation_id'] }
          expect(rows[conv_no_online.display_id]).to include('first_reply_seconds' => nil)
        end
      end
    end
  end
end
