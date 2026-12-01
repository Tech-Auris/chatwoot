require 'rails_helper'

# "Uma execução só": a run without contact that loads Públicos and sends them to a partner.
RSpec.describe Flows::Nodes::AudienceNode do
  let(:account) { create(:account, locale: 'en') }
  let(:vip) { create(:label, account: account, title: 'vip') }
  let(:optout) { create(:label, account: account, title: 'nao-enviar') }
  let(:contacts) { create_list(:contact, 5, account: account) }
  let(:first_audience) { static_audience('Inativos', contacts[0..2]) }
  let(:second_audience) { static_audience('Botox', contacts[2..4]) }
  let(:ok) { instance_double(Net::HTTPOK, code: '200', body: '{}') }
  let(:body) do
    '{"lote": {{ lote.numero }}, "de": {{ lote.total }}, ' \
      '"nomes": [{% for c in lote.contatos %}{{ c.nome | json }}{% unless forloop.last %},{% endunless %}{% endfor %}]}'
  end

  before { enable_flow_builder(account) }

  after { Current.reset }

  def static_audience(name, members)
    account.audiences.create!(name: name, kind: :static, source: 'manual').tap { |audience| audience.add_contacts(members.map(&:id)) }
  end

  def single_run_flow(audience: {}, batch_size: 2, trigger: { type: 'manual', run_mode: 'once' })
    published_flow(account: account, trigger: trigger,
                   nodes: [{ id: 'n_pub', type: 'audience', data: { audience_ids: [first_audience.id, second_audience.id] }.merge(audience) },
                           { id: 'n_hook', type: 'webhook',
                             data: { method: 'POST', url: 'https://api.parceiro.com/leads', body: body, batch_size: batch_size } },
                           { id: 'n_ok', type: 'end' }, { id: 'n_fail', type: 'end', data: { error: true, error_message: 'Parceiro recusou' } }],
                   edges: [%w[start out n_pub], %w[n_pub out n_hook], %w[n_hook success n_ok], %w[n_hook failure n_fail]])
  end

  def run(flow)
    execution = Flows::StartService.new(flow: flow, started_by: :manual).perform.execution
    run_flow_jobs
    execution.reload
  end

  it 'loads the Públicos once each contact and sends them in batches' do
    allow(SsrfFilter).to receive(:post).and_return(ok)
    execution = run(single_run_flow)

    expect(execution).to have_attributes(status: 'completed', contact_id: nil, conversation_id: nil)
    expect(execution.events.find_by(kind: 'audience_loaded').data['total']).to eq(5)
    expect(SsrfFilter).to have_received(:post).exactly(3).times
    expect(SsrfFilter).to have_received(:post)
      .with('https://api.parceiro.com/leads', hash_including(body: a_string_including('"lote": 3, "de": 3')))
    expect(execution.events.where(kind: 'http_request').pluck(:data).pluck('batch')).to eq([1, 2, 3])
  end

  it 'narrows by labels, sorts and limits, and stops at the first failed batch' do
    contacts[0].update!(label_list: ['vip'])
    contacts[1].update!(label_list: %w[vip nao-enviar])
    contacts[3].update!(label_list: ['vip'])
    failed = instance_double(Net::HTTPBadGateway, code: '502', body: 'bad gateway')
    allow(SsrfFilter).to receive(:post).and_return(failed)

    flow = single_run_flow(audience: { only_label_ids: [vip.id], except_label_ids: [optout.id], sort: 'name', limit: 1 }, batch_size: nil)
    entries = Flows::AudienceList.new(account, flow.published_version.node('n_pub')['data']).entries
    first = [contacts[0], contacts[3]].min_by(&:name)
    expect(entries).to eq([[first.id, first == contacts[0] ? 'Inativos' : 'Botox']])

    execution = run(flow)
    expect(execution).to have_attributes(status: 'failed', ended_reason: 'ended_with_error')
    expect(SsrfFilter).to have_received(:post).once
  end

  # Like n8n: one output to several blocks runs each path to its end, top one first.
  def parallel_flow(first_path_waits: false)
    hook = ->(id, url, y) { { id: id, type: 'webhook', position: { x: 600, y: y }, data: { method: 'POST', url: url, body: '{}' } } }
    nodes = [{ id: 'n_pub', type: 'audience', data: { audience_ids: [first_audience.id] } },
             hook.call('n_b', 'https://b.parceiro.com', 300), hook.call('n_a', 'https://a.parceiro.com', 0),
             { id: 'n_ok', type: 'end' }, { id: 'n_fail', type: 'end', data: { error: true } }]
    edges = [%w[start out n_pub], %w[n_pub out n_b], %w[n_a success n_ok], %w[n_a failure n_fail],
             %w[n_b success n_ok], %w[n_b failure n_fail]]
    if first_path_waits
      nodes << { id: 'n_wait', type: 'wait', position: { x: 300, y: -100 }, data: { mode: 'duration', amount: 10, unit: 'minutes' } }
      edges += [%w[n_pub out n_wait], %w[n_wait timeout n_a]]
    else
      edges << %w[n_pub out n_a]
    end
    published_flow(account: account, trigger: { type: 'manual', run_mode: 'once' }, nodes: nodes, edges: edges)
  end

  it 'runs parallel paths one after the other, top first, and ends with the last one' do
    urls = []
    allow(SsrfFilter).to receive(:post) { |url, _options| urls << url and ok }

    execution = run(parallel_flow)

    expect(urls).to eq(%w[https://a.parceiro.com https://b.parceiro.com])
    expect(execution).to have_attributes(status: 'completed', ended_reason: 'closed')
    expect(execution.events.where(kind: 'node_entered').pluck(:node_id)).to eq(%w[n_pub n_a n_ok n_b n_ok])
  end

  it 'keeps the paths still to run while one of them waits' do
    urls = []
    allow(SsrfFilter).to receive(:post) { |url, _options| urls << url and ok }

    execution = run(parallel_flow(first_path_waits: true))
    expect(execution).to have_attributes(status: 'waiting', waiting_for: 'time')
    expect(urls).to be_empty

    travel 11.minutes do
      Flows::RunJob.perform_now(execution.id, 'kind' => 'timeout')
      run_flow_jobs
    end
    expect(urls).to eq(%w[https://a.parceiro.com https://b.parceiro.com])
    expect(execution.reload.status).to eq('completed')
  end

  it 'refuses parallel paths in a flow that runs per contact' do
    flow = parallel_flow
    flow.update!(trigger: { type: 'manual', run_mode: 'per_contact' })
    graph = flow_graph([{ id: 'n_a', type: 'end' }, { id: 'n_b', type: 'end' }], [%w[start out n_a], %w[start out n_b]])
    flow.update!(draft_graph: graph)

    expect(Flows::GraphValidator.new(flow.reload).errors).to include(a_hash_including(code: 'parallel_paths', node_id: 'start', handle: 'out'))
  end

  it 'refuses conversation blocks in a single run, and the Público in a per-contact flow' do
    flow = create(:flow, account: account, trigger: { type: 'manual', run_mode: 'once' },
                         draft_graph: flow_graph([{ id: 'n_msg', type: 'message', data: { messages: [{ kind: 'text', content: 'Oi' }] } }],
                                                 [%w[start out n_msg]]))
    expect(Flows::GraphValidator.new(flow).errors.pluck(:code)).to include('needs_contact')

    graph = flow_graph([{ id: 'n_pub', type: 'audience', data: { audience_ids: [first_audience.id] } }], [%w[start out n_pub]])
    flow.update!(trigger: { type: 'manual' }, draft_graph: graph)
    expect(Flows::GraphValidator.new(flow.reload).errors.pluck(:code)).to include('needs_single_run')
  end

  it 'runs once per schedule, not per contact, and not while the last run is going' do
    allow(SsrfFilter).to receive(:post).and_return(ok)
    flow = single_run_flow(trigger: { type: 'scheduled', run_mode: 'once', schedule: { time: '08:00', days: (0..6).to_a } })
    travel_to(Time.zone.parse('2026-12-07 11:05 UTC')) do # 08:05 in São Paulo
      expect { Flows::ScheduledTriggerJob.perform_now }.to change(flow.executions, :count).by(1)
      flow.update_columns(last_scheduled_at: nil) # rubocop:disable Rails/SkipsModelValidations
      expect { Flows::ScheduledTriggerJob.perform_now }.not_to change(flow.executions, :count)
    end
  end
end
