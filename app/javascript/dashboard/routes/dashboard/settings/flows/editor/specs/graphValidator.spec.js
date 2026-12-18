import { validateGraph } from '../graphValidator';

const node = (id, type, data = {}) => ({
  id,
  type,
  position: { x: 0, y: 0 },
  data,
});
const edge = (source, sourceHandle, target) => ({
  id: `e_${source}_${sourceHandle}_${target}`,
  source,
  sourceHandle,
  target,
});

const start = node('start', 'start');
const settings = node('settings', 'settings');
const message = id =>
  node(id, 'message', { messages: [{ kind: 'text', content: 'Oi' }] });
const condition = id =>
  node(id, 'condition', {
    branches: [
      {
        id: 'b1',
        name: 'Novo',
        rules: [
          { attribute_type: 'history', operator: 'equal_to', values: ['new'] },
        ],
      },
    ],
  });
const secretary = id => node(id, 'secretary', { message: '', note: '' });
const menu = id =>
  node(id, 'menu', {
    content: 'Escolha',
    options: [{ id: 'a', title: 'Agendar', aliases: [] }],
  });

const codes = issues => issues.map(issue => issue.code);

describe('validateGraph', () => {
  it('accepts a loop that goes through the Secretária', () => {
    const graph = {
      nodes: [start, settings, secretary('n_sec'), menu('n_menu')],
      edges: [
        edge('start', 'out', 'n_sec'),
        edge('n_sec', 'transferred', 'n_menu'),
        edge('n_menu', 'opt_a', 'n_sec'),
        edge('n_menu', 'invalid', 'n_menu'),
        edge('n_menu', 'no_reply', 'n_sec'),
      ],
    };

    const { errors, warnings } = validateGraph(graph);

    expect(errors).toEqual([]);
    expect(warnings).toEqual([]);
  });

  it('rejects a loop made only of message and condition blocks', () => {
    const graph = {
      nodes: [start, settings, message('n_msg'), condition('n_cond')],
      edges: [
        edge('start', 'out', 'n_msg'),
        edge('n_msg', 'out', 'n_cond'),
        edge('n_cond', 'branch_b1', 'n_msg'),
        edge('n_cond', 'else', 'n_msg'),
      ],
    };

    const { errors } = validateGraph(graph);

    expect(codes(errors)).toEqual(['cycle_without_wait']);
    expect(errors[0].node_ids.sort()).toEqual(['n_cond', 'n_msg']);
  });

  it('reports a required output with no edge', () => {
    const graph = {
      nodes: [start, settings, condition('n_cond'), secretary('n_sec')],
      edges: [
        edge('start', 'out', 'n_cond'),
        edge('n_cond', 'branch_b1', 'n_sec'),
      ],
    };

    const { errors } = validateGraph(graph);

    expect(errors).toEqual([
      expect.objectContaining({
        code: 'missing_edge',
        node_id: 'n_cond',
        handle: 'else',
      }),
    ]);
  });

  it('allows the Secretária output to stay unconnected', () => {
    const graph = {
      nodes: [start, settings, secretary('n_sec')],
      edges: [edge('start', 'out', 'n_sec')],
    };

    expect(validateGraph(graph).issues).toEqual([]);
  });

  it('warns about blocks not reachable from the start', () => {
    const graph = {
      nodes: [start, settings, secretary('n_sec'), secretary('n_orphan')],
      edges: [edge('start', 'out', 'n_sec')],
    };

    const { errors, warnings } = validateGraph(graph);

    expect(errors).toEqual([]);
    expect(warnings).toEqual([
      expect.objectContaining({ code: 'unreachable', node_id: 'n_orphan' }),
    ]);
  });

  it('keeps single-run flows to blocks without conversation, and the Público to them', () => {
    const audience = {
      id: 'n_pub',
      type: 'audience',
      position: { x: 0, y: 0 },
      data: { audience_ids: [1] },
    };
    const graph = {
      nodes: [start, settings, audience, secretary('n_sec')],
      edges: [edge('start', 'out', 'n_pub'), edge('n_pub', 'out', 'n_sec')],
    };
    const once = { trigger: { type: 'manual', run_mode: 'once' } };
    const errorsFor = flow =>
      validateGraph(graph, { flow }).errors.map(({ code, node_id: id }) => [
        code,
        id,
      ]);

    expect(errorsFor(once)).toEqual([['needs_contact', 'n_sec']]);
    expect(errorsFor({ trigger: { type: 'manual' } })).toContainEqual([
      'needs_single_run',
      'n_pub',
    ]);
  });

  it('ignores sticky notes', () => {
    const note = {
      id: 'n_note',
      type: 'sticky',
      position: { x: 0, y: 0 },
      data: { content: 'Lembrete', color: 'amber', width: 260, height: 180 },
    };
    const graph = {
      nodes: [start, settings, secretary('n_sec'), note],
      edges: [edge('start', 'out', 'n_sec')],
    };

    expect(validateGraph(graph).issues).toEqual([]);
  });

  it('warns when no_reply uses the flow default', () => {
    const graph = {
      nodes: [start, settings, menu('n_menu'), secretary('n_sec')],
      edges: [
        edge('start', 'out', 'n_menu'),
        edge('n_menu', 'opt_a', 'n_sec'),
        edge('n_menu', 'invalid', 'n_sec'),
      ],
    };

    const { errors, warnings } = validateGraph(graph);

    expect(errors).toEqual([]);
    expect(warnings).toEqual([
      expect.objectContaining({ code: 'no_reply_default', handle: 'no_reply' }),
    ]);
  });

  it('warns when a flow not started by the patient opens with a menu or question', () => {
    const graph = {
      nodes: [start, settings, menu('n_menu')],
      edges: [edge('start', 'out', 'n_menu')],
    };

    ['manual', 'event', 'pipeline_stage', 'scheduled', 'webhook'].forEach(
      type => {
        const { warnings } = validateGraph(graph, {
          flow: { trigger: { type } },
        });
        expect(warnings).toContainEqual(
          expect.objectContaining({
            code: 'automation_without_template',
            node_id: 'n_menu',
          })
        );
      }
    );
  });

  it('does not warn when the outbound flow opens with a template or no reply block', () => {
    const template = node('n_t', 'template', {
      inbox_id: 1,
      template_name: 'confirmacao',
      buttons: [],
    });
    const withTemplate = {
      nodes: [start, settings, template],
      edges: [edge('start', 'out', 'n_t')],
    };
    const withSecretary = {
      nodes: [start, settings, secretary('n_sec')],
      edges: [edge('start', 'out', 'n_sec')],
    };
    const ctx = { flow: { trigger: { type: 'manual' } } };

    expect(codes(validateGraph(withTemplate, ctx).warnings)).not.toContain(
      'automation_without_template'
    );
    expect(codes(validateGraph(withSecretary, ctx).warnings)).not.toContain(
      'automation_without_template'
    );
  });

  it('does not warn when the patient starts the flow', () => {
    const graph = {
      nodes: [start, settings, menu('n_menu')],
      edges: [edge('start', 'out', 'n_menu')],
    };

    const { warnings } = validateGraph(graph, {
      flow: { trigger: { type: 'conversation_started' } },
    });

    expect(codes(warnings)).not.toContain('automation_without_template');
  });

  describe('invalid_trigger', () => {
    const graph = {
      nodes: [start, settings, secretary('n_sec')],
      edges: [edge('start', 'out', 'n_sec')],
    };
    const triggerFields = trigger =>
      validateGraph(graph, { flow: { trigger } })
        .errors.filter(issue => issue.code === 'invalid_trigger')
        .map(issue => issue.field);

    it('rejects an unknown type and a keyword trigger without words', () => {
      expect(triggerFields({ type: 'nope' })).toEqual(['type']);
      // A deleted gatilho ("Excluir gatilho") keeps its settings without a type.
      expect(triggerFields({ type: null, event: {} })).toEqual(['type']);
      expect(triggerFields({ type: 'keyword', keywords: [' '] })).toEqual([
        'keywords',
      ]);
    });

    it('needs the stages of a pipeline trigger', () => {
      expect(
        triggerFields({ type: 'pipeline_stage', pipeline_stage_ids: [] })
      ).toEqual(['pipeline_stage_ids']);
      expect(
        triggerFields({ type: 'pipeline_stage', pipeline_stage_ids: [3] })
      ).toEqual([]);
    });

    it('needs the time, the days and an audience of a scheduled trigger', () => {
      expect(
        triggerFields({
          type: 'scheduled',
          schedule: { time: '', days: [], label_ids: [] },
        })
      ).toEqual(['schedule.time', 'schedule.days', 'schedule.audience']);
      expect(
        triggerFields({
          type: 'scheduled',
          schedule: { time: '09:00', days: [1], funnel_stage_ids: [2] },
        })
      ).toEqual([]);
    });

    it('needs an event with complete conditions', () => {
      const event = conditions => ({
        type: 'event',
        event: { event_name: 'conversation_created', conditions },
      });

      expect(triggerFields(event([]))).toEqual([]);
      expect(
        triggerFields(
          event([
            {
              attribute_key: 'status',
              filter_operator: 'equal_to',
              values: [],
            },
          ])
        )
      ).toEqual(['event']);
      expect(
        triggerFields(
          event([
            {
              attribute_key: 'status',
              filter_operator: 'equal_to',
              values: ['open'],
            },
          ])
        )
      ).toEqual([]);
      expect(triggerFields({ type: 'event', event: {} })).toEqual(['event']);
    });

    it('accepts the webhook and manual triggers as they are', () => {
      expect(triggerFields({ type: 'webhook' })).toEqual([]);
      expect(triggerFields({ type: 'manual' })).toEqual([]);
    });
  });

  it('reports empty required fields', () => {
    const graph = {
      nodes: [
        start,
        settings,
        node('n_q', 'question', { content: '', target: {} }),
      ],
      edges: [edge('start', 'out', 'n_q')],
    };

    const fields = validateGraph(graph)
      .errors.filter(issue => issue.code === 'required_field')
      .map(issue => issue.field);

    expect(fields).toEqual(['content', 'target']);
  });

  it('rejects more than 150 blocks', () => {
    const many = Array.from({ length: 150 }, (_, index) =>
      secretary(`n_${index}`)
    );
    const graph = { nodes: [start, settings, ...many], edges: [] };

    expect(codes(validateGraph(graph).errors)).toContain('too_many_nodes');
  });
});
