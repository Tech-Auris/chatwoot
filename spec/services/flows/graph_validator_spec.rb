require 'rails_helper'

RSpec.describe Flows::GraphValidator do
  let(:flow) { create(:flow) }

  def issues(nodes, edges)
    flow.draft_graph = flow_graph(nodes, edges)
    validator = described_class.new(flow)
    [validator.errors.pluck(:code), validator.warnings.pluck(:code)]
  end

  it 'allows a loop through the Secretária and an unconnected Secretária output' do
    errors, = issues([{ id: 's', type: 'secretary' }, { id: 'm', type: 'menu', data: { content: 'Voltar?', options: [{ id: 'y', title: 'Sim' }] } }],
                     [%w[start out s], %w[s transferred m], %w[m opt_y s], %w[m invalid s]])
    expect(errors).to be_empty
  end

  it 'refuses a loop without a waiting block, missing outputs and unsafe URLs' do
    rule = { attribute_type: 'label', operator: 'equal_to', values: ['vip'] }
    errors, = issues([{ id: 'c', type: 'condition', data: { branches: [{ id: 'x', name: 'X', rules: [rule] }] } },
                      { id: 'w', type: 'webhook', data: { method: 'POST', url: 'https://169.254.169.254/latest' } }],
                     [%w[start out c], %w[c branch_x c], %w[c else w]])
    expect(errors).to include('cycle_without_wait', 'missing_edge', 'invalid_url')
  end

  it 'gives a template without buttons a single "Em seguida" output that does not break a loop' do
    template = { id: 't', type: 'template', data: { inbox_id: 1, template_name: 'aviso' } }
    errors, warnings = issues([template, { id: 'e', type: 'end' }], [%w[start out t], %w[t out e]])
    expect(errors).to be_empty
    expect(warnings).not_to include('no_reply_default')

    errors, = issues([template], [%w[start out t], %w[t out t]])
    expect(errors).to include('cycle_without_wait')
  end

  it 'ignores sticky notes: no outputs, never unreachable' do
    note = { id: 'n', type: 'sticky', data: { content: 'Lembrete', color: 'amber', width: 260, height: 180 } }
    errors, warnings = issues([note, { id: 'e', type: 'end' }], [%w[start out e]])
    expect(errors).to be_empty
    expect(warnings).to be_empty
  end

  it 'warns on unreachable blocks' do
    _, warnings = issues([{ id: 'e', type: 'end' }, { id: 'x', type: 'end' }], [%w[start out e]])
    expect(warnings).to include('unreachable')
  end

  it 'refuses a scheduled trigger without an audience and an event the Automations would refuse' do
    flow.trigger = flow.trigger.merge('type' => 'scheduled', 'schedule' => { 'time' => '09:00', 'days' => [1] })
    errors, = issues([{ id: 'e', type: 'end' }], [%w[start out e]])
    expect(errors).to include('invalid_trigger')

    flow.trigger = flow.trigger.merge('type' => 'event', 'event' => { 'event_name' => 'conversation_created',
                                                                      'conditions' => [{ 'attribute_key' => 'nope', 'filter_operator' => 'equal_to',
                                                                                         'values' => ['x'], 'query_operator' => nil }] })
    errors, = issues([{ id: 'e', type: 'end' }], [%w[start out e]])
    expect(errors).to include('invalid_trigger')
  end

  it 'refuses waits longer than 30 days' do
    errors, = issues([{ id: 'w', type: 'wait', data: { mode: 'duration', amount: 31, unit: 'days' } }, { id: 'e', type: 'end' }],
                     [%w[start out w], %w[w timeout e]])
    expect(errors).to include('wait_too_long')
  end
end
