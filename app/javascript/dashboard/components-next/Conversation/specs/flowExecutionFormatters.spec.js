import {
  endedReasonText,
  executionNextStep,
  executionSituation,
  flowEventText,
  flowTimelineItem,
  formatFlowTime,
  holdsConversation,
  isConductingFlow,
  isFailedFlowEvent,
} from '../flowExecutionFormatters';

const KNOWN_KEYS = [
  'FLOW_CONVERSATION.EVENTS.STARTED',
  'FLOW_CONVERSATION.EVENTS.OPTION_MATCHED',
  'FLOW_CONVERSATION.EVENTS.HTTP_REQUEST',
  'FLOW_CONVERSATION.EVENTS.HTTP_REQUEST_FAILED',
  'FLOW_CONVERSATION.EVENTS.SECRETARY_TRANSFERRED',
  'FLOW_CONVERSATION.EVENTS.SECRETARY_TRANSFERRED_TO_TEAM',
  'FLOW_CONVERSATION.EVENTS.FINISHED',
  'FLOW_CONVERSATION.EVENTS.WAITING',
  'FLOW_CONVERSATION.EVENTS.MESSAGE_SENT',
  'FLOW_CONVERSATION.EVENTS.CRM_ACTION',
  'FLOW_CONVERSATION.TRIGGER_TYPES.KEYWORD',
  'FLOW_CONVERSATION.STARTED_BY.AUTOMATION',
  'FLOW_CONVERSATION.TRANSFERRED_BY.AGENT',
  'FLOW_CONVERSATION.ENDED_REASONS.HUMAN_REPLIED',
  'FLOW_CONVERSATION.ENDED_STATUS.STOPPED',
  'FLOW_CONVERSATION.WAITING_FOR.REPLY',
];

const i18n = {
  t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
  te: key => KNOWN_KEYS.includes(key),
};

const event = (kind, data) => ({ id: 1, kind, data, created_at: 1732900000 });

describe('flowEventText', () => {
  it('names the trigger type when the flow started from a trigger', () => {
    expect(
      flowEventText(
        i18n,
        event('started', {
          flow_name: 'Triagem',
          started_by: 'trigger',
          trigger_type: 'keyword',
        })
      )
    ).toBe(
      'FLOW_CONVERSATION.EVENTS.STARTED {"flowName":"Triagem","origin":"FLOW_CONVERSATION.TRIGGER_TYPES.KEYWORD"}'
    );
  });

  it('names who started it otherwise', () => {
    expect(
      flowEventText(
        i18n,
        event('started', { flow_name: 'Triagem', started_by: 'automation' })
      )
    ).toContain('"origin":"FLOW_CONVERSATION.STARTED_BY.AUTOMATION"');
  });

  it('interpolates the recognized option', () => {
    expect(
      flowEventText(
        i18n,
        event('option_matched', {
          node_name: 'Menu inicial',
          option_title: 'Agendar',
        })
      )
    ).toBe(
      'FLOW_CONVERSATION.EVENTS.OPTION_MATCHED {"nodeName":"Menu inicial","optionTitle":"Agendar"}'
    );
  });

  it('reads a failed HTTP call with its error', () => {
    expect(
      flowEventText(
        i18n,
        event('http_request', {
          method: 'POST',
          url: 'https://erp.example/api',
          error: 'timeout',
        })
      )
    ).toMatch(/^FLOW_CONVERSATION\.EVENTS\.HTTP_REQUEST_FAILED .*"timeout"/);
  });

  it('reads a Secretária transfer with or without a next block', () => {
    expect(
      flowEventText(
        i18n,
        event('secretary_transferred', {
          by: 'agent',
          by_name: 'Ana',
          next_node_name: 'Recepção',
        })
      )
    ).toBe(
      'FLOW_CONVERSATION.EVENTS.SECRETARY_TRANSFERRED {"by":"FLOW_CONVERSATION.TRANSFERRED_BY.AGENT (Ana)","nextNodeName":"Recepção"}'
    );
    expect(
      flowEventText(
        i18n,
        event('secretary_transferred', { by: 'n8n', next_node_name: null })
      )
    ).toMatch(/^FLOW_CONVERSATION\.EVENTS\.SECRETARY_TRANSFERRED_TO_TEAM/);
  });

  it('translates the finished reason and the waiting target', () => {
    expect(
      flowEventText(i18n, event('finished', { reason: 'human_replied' }))
    ).toContain('FLOW_CONVERSATION.ENDED_REASONS.HUMAN_REPLIED');
    expect(
      flowEventText(i18n, event('waiting', { waiting_for: 'reply' }))
    ).toContain('FLOW_CONVERSATION.WAITING_FOR.REPLY');
  });

  it('cuts long message contents', () => {
    const text = flowEventText(
      i18n,
      event('message_sent', {
        node_name: 'Boas-vindas',
        content: 'a'.repeat(300),
      })
    );
    expect(text).toContain(`${'a'.repeat(120)}…`);
    expect(text).not.toContain('a'.repeat(121));
  });

  it('falls back to the raw kind or value when there is no translation', () => {
    expect(flowEventText(i18n, event('brand_new_kind', {}))).toBe(
      'brand_new_kind'
    );
    expect(
      flowEventText(i18n, event('finished', { reason: 'brand_new_reason' }))
    ).toContain('"reason":"brand_new_reason"');
  });
});

describe('execution texts', () => {
  const dueAt = 1732900000;

  it('reads the situation', () => {
    expect(executionSituation(i18n, { waiting_for: 'secretary' })).toBe(
      'FLOW_CONVERSATION.SITUATION.SECRETARY'
    );
    expect(
      executionSituation(i18n, { waiting_for: 'time', due_at: dueAt })
    ).toBe(
      `FLOW_CONVERSATION.SITUATION.WAITING_UNTIL {"time":"${formatFlowTime(dueAt)}"}`
    );
    expect(executionSituation(i18n, { status: 'running' })).toBe(
      'FLOW_CONVERSATION.SITUATION.RUNNING'
    );
  });

  it('reads the next step', () => {
    expect(
      executionNextStep(i18n, {
        waiting_for: 'secretary',
        next_on_transfer: null,
      })
    ).toBe('FLOW_CONVERSATION.CURRENT.ON_TRANSFER_TEAM');
    expect(
      executionNextStep(i18n, { waiting_for: 'reply', due_at: dueAt })
    ).toMatch(/^FLOW_CONVERSATION\.CURRENT\.TIMEOUT_REPLY/);
    expect(executionNextStep(i18n, { status: 'running' })).toBe('');
  });

  it('reads how an execution ended', () => {
    expect(
      endedReasonText(i18n, {
        ended_reason: 'human_replied',
        status: 'completed',
      })
    ).toBe('FLOW_CONVERSATION.ENDED_REASONS.HUMAN_REPLIED');
    expect(
      endedReasonText(i18n, { ended_reason: null, status: 'stopped' })
    ).toBe('FLOW_CONVERSATION.ENDED_STATUS.STOPPED');
  });

  it('is "in flow" only for the run that took over the conversation', () => {
    expect(isConductingFlow({ waiting_for: 'reply', takeover: true })).toBe(
      true
    );
    expect(isConductingFlow({ waiting_for: 'time', takeover: false })).toBe(
      false
    );
    expect(
      isConductingFlow({ waiting_for: 'secretary', takeover: false })
    ).toBe(false);
    expect(isConductingFlow(null)).toBe(false);
  });

  it('holds the conversation when it took over or waits on the Secretária', () => {
    expect(holdsConversation({ takeover: true })).toBe(true);
    expect(holdsConversation({ waiting_for: 'secretary' })).toBe(true);
    expect(holdsConversation({ waiting_for: 'time', takeover: false })).toBe(
      false
    );
  });

  it('names every Automations action of an "Ações" block', () => {
    expect(
      flowEventText(i18n, event('crm_action', { action_name: 'assign_team' }))
    ).toContain('AUTOMATION.ACTIONS.ASSIGN_TEAM');
  });
});

describe('flowTimelineItem', () => {
  it('builds a timeline line with the node, time and text', () => {
    const now = Math.floor(Date.now() / 1000);
    const item = flowTimelineItem(i18n, {
      id: 4,
      kind: 'option_matched',
      node_id: 'n_menu',
      data: { node_name: 'Menu', option_title: 'Agendar' },
      created_at: now,
    });

    expect(item).toEqual({
      id: 4,
      nodeId: 'n_menu',
      time: formatFlowTime(now),
      text: 'FLOW_CONVERSATION.EVENTS.OPTION_MATCHED {"nodeName":"Menu","optionTitle":"Agendar"}',
      failed: false,
    });
  });

  it('shows the day for events before today', () => {
    expect(flowTimelineItem(i18n, event('finished', {})).time).toMatch(
      /^\d{1,2} \w{3}, \d{2}:\d{2}$/
    );
  });
});

describe('isFailedFlowEvent', () => {
  it('flags failures and error endings only', () => {
    expect(isFailedFlowEvent(event('crm_action_failed', {}))).toBe(true);
    expect(isFailedFlowEvent(event('http_request', { error: 'timeout' }))).toBe(
      true
    );
    expect(isFailedFlowEvent(event('http_request', { status: 200 }))).toBe(
      false
    );
    expect(isFailedFlowEvent(event('finished', { reason: 'error' }))).toBe(
      true
    );
    expect(isFailedFlowEvent(event('finished', { reason: 'closed' }))).toBe(
      false
    );
  });
});
