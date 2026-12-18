import {
  BLOCK_TYPES,
  isValidWebhookUrl,
  outputsFor,
  paletteTypes,
  waitsFor,
} from '../blockTypes';

const handles = node => outputsFor(node).map(output => output.handle);

describe('blockTypes', () => {
  it('gives the menu one output per option plus invalid and an optional no_reply', () => {
    const node = {
      type: 'menu',
      data: {
        options: [
          { id: 'a', title: 'Agendar' },
          { id: 'b', title: '' },
        ],
      },
    };

    const outputs = outputsFor(node);

    expect(handles(node)).toEqual(['opt_a', 'opt_b', 'invalid', 'no_reply']);
    expect(outputs[0].label).toBe('Agendar');
    expect(outputs[1].labelParams).toEqual({ n: 2 });
    expect(outputs.find(output => output.handle === 'no_reply').optional).toBe(
      true
    );
  });

  it('gives the condition one output per branch plus else', () => {
    const node = {
      type: 'condition',
      data: { branches: [{ id: 'x', name: 'VIP', rules: [] }, { id: 'y' }] },
    };

    expect(handles(node)).toEqual(['branch_x', 'branch_y', 'else']);
  });

  it('switches schedule outputs with the mode', () => {
    const ranges = {
      type: 'schedule',
      data: { mode: 'ranges', ranges: [{ id: 'm' }, { id: 't' }] },
    };
    const inboxHours = { type: 'schedule', data: { mode: 'inbox_hours' } };

    expect(handles(ranges)).toEqual(['range_m', 'range_t', 'default']);
    expect(handles(inboxHours)).toEqual(['open', 'closed']);
  });

  it('has an optional transferred output on the Secretária and none on terminal blocks', () => {
    expect(outputsFor({ type: 'secretary', data: {} })).toEqual([
      expect.objectContaining({ handle: 'transferred', optional: true }),
    ]);
    expect(outputsFor({ type: 'transfer', data: {} })).toEqual([]);
    expect(outputsFor({ type: 'end', data: {} })).toEqual([]);
  });

  it('marks the waiting block types', () => {
    const waiting = Object.entries(BLOCK_TYPES)
      .filter(([, block]) => block.waits)
      .map(([type]) => type);

    expect(waiting).toEqual([
      'question',
      'menu',
      'template',
      'wait',
      'secretary',
    ]);
  });

  it('sends a template without buttons straight on, without waiting', () => {
    const plain = { type: 'template', data: { buttons: [] } };
    const withButtons = {
      type: 'template',
      data: { buttons: [{ id: 'y', title: 'Sim' }] },
    };

    expect(handles(plain)).toEqual(['out']);
    expect(waitsFor(plain)).toBeNull();
    expect(handles(withButtons)).toEqual(['opt_y', 'invalid', 'no_reply']);
    expect(waitsFor(withButtons)).toBe('reply');
  });

  it('flags a Mensagem sent through an inbox that no longer exists', () => {
    const node = {
      id: 'm',
      type: 'message',
      data: { inbox_id: 9, messages: [{ kind: 'text', content: 'Oi' }] },
    };
    const validate = BLOCK_TYPES.message.validate;

    expect(validate(node, { inboxes: [{ id: 9, name: 'Recepção' }] })).toEqual(
      []
    );
    expect(validate(node, { inboxes: [{ id: 1, name: 'Outra' }] })).toEqual([
      expect.objectContaining({ field: 'inbox_id' }),
    ]);
  });

  it('keeps the sticky note out of the blocks list, unconnectable and without outputs', () => {
    expect(paletteTypes().map(block => block.type)).not.toContain('sticky');
    expect(BLOCK_TYPES.sticky.hasTarget).toBe(false);
    expect(handles({ type: 'sticky', data: {} })).toEqual([]);
  });

  it('gives Executar fluxo Concluído/Erro and refuses itself or a missing flow', () => {
    const node = { id: 'n', type: 'subflow', data: { flow_id: 7 } };
    const ctx = { flow: { id: 7 }, flows: [{ id: 7 }, { id: 8 }] };
    expect(handles(node)).toEqual(['done', 'failed']);
    expect(BLOCK_TYPES.subflow.validate(node, ctx)).toEqual([
      expect.objectContaining({ code: 'missing_reference', kind: 'flow' }),
    ]);
    expect(
      BLOCK_TYPES.subflow.validate({ ...node, data: { flow_id: 8 } }, ctx)
    ).toEqual([]);
    expect(
      BLOCK_TYPES.subflow.validate({ ...node, data: { flow_id: null } }, ctx)
    ).toEqual([expect.objectContaining({ code: 'required_field' })]);
  });

  it('sums up an Encerrar that ends with an error', () => {
    const t = (key, params) => `${key} ${JSON.stringify(params || {})}`;
    expect(
      BLOCK_TYPES.end.summary({ error: true, error_message: 'Recusado' }, t)
    ).toBe('FLOW_EDITOR.SUMMARY.END_ERROR {"reason":"Recusado"}');
  });

  it('accepts only public https webhook URLs', () => {
    expect(isValidWebhookUrl('https://api.example.com/hook')).toBe(true);
    expect(isValidWebhookUrl('http://api.example.com/hook')).toBe(false);
    expect(isValidWebhookUrl('https://localhost/hook')).toBe(false);
    expect(isValidWebhookUrl('https://192.168.0.10/hook')).toBe(false);
    expect(isValidWebhookUrl('not a url')).toBe(false);
  });

  it('rejects waits longer than 30 days', () => {
    const node = {
      id: 'n_w',
      type: 'wait',
      data: { mode: 'duration', amount: 31, unit: 'days' },
    };

    expect(BLOCK_TYPES.wait.validate(node)).toEqual([
      expect.objectContaining({ code: 'wait_too_long', node_id: 'n_w' }),
    ]);
  });

  describe('crm_action ("Ações")', () => {
    const block = actions => ({
      id: 'n_a',
      type: 'crm_action',
      data: { actions },
    });
    const t = (key, params) =>
      params ? `${key} ${JSON.stringify(params)}` : key;

    it('accepts any Automations action with its params', () => {
      expect(
        BLOCK_TYPES.crm_action.validate(
          block([
            { action_name: 'send_message', action_params: ['Oi!'] },
            { action_name: 'assign_team', action_params: [4] },
            { action_name: 'resolve_conversation', action_params: [] },
            {
              action_name: 'set_custom_attribute',
              action_params: [{ target: 'contact', key: 'cpf', value: '1' }],
            },
          ])
        )
      ).toEqual([]);
    });

    it('asks for the params an action needs, and the attribute of "Definir atributo"', () => {
      const issues = actions => BLOCK_TYPES.crm_action.validate(block(actions));

      expect(issues([])).toHaveLength(1);
      expect(
        issues([{ action_name: 'send_message', action_params: [' '] }])
      ).toEqual([expect.objectContaining({ field: 'actions' })]);
      expect(
        issues([
          {
            action_name: 'set_custom_attribute',
            action_params: [{ target: 'contact', key: '', value: '' }],
          },
        ])
      ).toHaveLength(1);
      expect(
        issues([{ action_name: 'add_private_note', action_params: [' '] }])
      ).toHaveLength(1);
      expect(
        issues([
          {
            action_name: 'add_private_note',
            action_params: ['[@Ana](mention://user/7/Ana) pode assumir?'],
          },
        ])
      ).toEqual([]);
    });

    it('lists the actions by their Automations names', () => {
      expect(
        BLOCK_TYPES.crm_action.summary(
          {
            actions: [
              { action_name: 'assign_team', action_params: [4] },
              { action_name: 'set_custom_attribute', action_params: [] },
              { action_name: 'add_private_note', action_params: ['Oi'] },
            ],
          },
          t
        )
      ).toBe(
        'AUTOMATION.ACTIONS.ASSIGN_TEAM · FLOW_BLOCKS.CRM_ACTION.ACTIONS.SET_CUSTOM_ATTRIBUTE · FLOW_BLOCKS.CRM_ACTION.ACTIONS.ADD_PRIVATE_NOTE'
      );
    });
  });

  it('summarizes the Início with the trigger', () => {
    const t = (key, params) =>
      params ? `${key} ${JSON.stringify(params)}` : key;

    expect(
      BLOCK_TYPES.start.summary({}, t, {
        flow: { trigger: { type: 'webhook' } },
      })
    ).toBe('FLOWS.TRIGGER_SUMMARY.WEBHOOK');
  });
});
