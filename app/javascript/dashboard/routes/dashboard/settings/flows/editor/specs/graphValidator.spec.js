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

  it('warns when the default flow has no path to the Secretária', () => {
    const graph = {
      nodes: [start, settings, node('n_end', 'end', { message: '' })],
      edges: [edge('start', 'out', 'n_end')],
    };

    const { warnings } = validateGraph(graph, {
      flow: { system_key: 'default_attendance' },
    });

    expect(codes(warnings)).toEqual(['default_flow_without_secretary']);
  });

  it('warns when a manual flow does not start with a template', () => {
    const graph = {
      nodes: [start, settings, secretary('n_sec')],
      edges: [edge('start', 'out', 'n_sec')],
    };

    const { warnings } = validateGraph(graph, {
      flow: { trigger: { type: 'manual' } },
    });

    expect(warnings).toEqual([
      expect.objectContaining({
        code: 'automation_without_template',
        node_id: 'n_sec',
      }),
    ]);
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
