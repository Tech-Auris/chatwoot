import { HISTORY_LIMIT, useFlowEditor } from '../useFlowEditor';

const buildFlow = () => ({
  id: 7,
  name: 'Triagem',
  status: 'draft',
  lock_version: 3,
  trigger: { type: 'conversation_started' },
  settings: { max_attempts: 3 },
  updated_at: 1732900000,
  draft_graph: {
    nodes: [
      { id: 'start', type: 'start', position: { x: 0, y: 0 }, data: {} },
      {
        id: 'settings',
        type: 'settings',
        position: { x: 0, y: -200 },
        data: {},
      },
    ],
    edges: [],
    viewport: { x: 0, y: 0, zoom: 1 },
  },
});

const buildApi = () => ({
  show: vi.fn().mockResolvedValue({ data: buildFlow() }),
  update: vi.fn().mockResolvedValue({
    data: { lock_version: 4, has_unpublished_changes: true, updated_at: 1 },
  }),
});

const setup = async () => {
  const api = buildApi();
  const editor = useFlowEditor({ api, autosaveDelay: 3000 });
  await editor.load(7);
  return { api, editor };
};

const nodeIds = editor => editor.nodes.value.map(node => node.id);

describe('useFlowEditor', () => {
  beforeEach(() => vi.useFakeTimers());
  afterEach(() => vi.useRealTimers());

  it('undoes and redoes adding, connecting, moving, editing and deleting', async () => {
    const { editor } = await setup();

    const message = editor.addNode('message', { x: 300, y: 0 });
    editor.connect({
      source: 'start',
      sourceHandle: 'out',
      target: message.id,
    });
    editor.moveNodes([{ id: message.id, position: { x: 400, y: 50 } }]);
    editor.updateNodeData(message.id, { ...message.data, name: 'Boas-vindas' });
    editor.removeNodes([message.id]);

    expect(nodeIds(editor)).toEqual(['start', 'settings']);
    expect(editor.edges.value).toEqual([]);

    editor.undo();
    expect(nodeIds(editor)).toContain(message.id);
    expect(editor.edges.value).toHaveLength(1);
    expect(editor.nodes.value[2].data.name).toBe('Boas-vindas');

    editor.undo();
    expect(editor.nodes.value[2].data.name).toBe('');

    editor.undo();
    expect(editor.nodes.value[2].position).toEqual({ x: 300, y: 0 });

    editor.undo();
    expect(editor.edges.value).toEqual([]);

    editor.undo();
    expect(nodeIds(editor)).toEqual(['start', 'settings']);
    expect(editor.canUndo.value).toBe(false);

    editor.redo();
    editor.redo();
    expect(editor.edges.value).toHaveLength(1);
    expect(editor.canRedo.value).toBe(true);

    editor.addNode('end', { x: 0, y: 0 });
    expect(editor.canRedo.value).toBe(false);
  });

  it(`keeps at most ${HISTORY_LIMIT} undo states`, async () => {
    const { editor } = await setup();

    Array.from({ length: HISTORY_LIMIT + 10 }).forEach(() =>
      editor.addNode('end', { x: 0, y: 0 })
    );
    Array.from({ length: HISTORY_LIMIT + 10 }).forEach(() => editor.undo());

    expect(editor.nodes.value).toHaveLength(12);
  });

  it('replaces the edge of a handle when connecting it again', async () => {
    const { editor } = await setup();
    const first = editor.addNode('end', { x: 0, y: 0 });
    const second = editor.addNode('end', { x: 0, y: 0 });

    editor.connect({ source: 'start', sourceHandle: 'out', target: first.id });
    editor.connect({ source: 'start', sourceHandle: 'out', target: second.id });

    expect(editor.edges.value).toEqual([
      expect.objectContaining({ source: 'start', target: second.id }),
    ]);
  });

  it('never deletes or duplicates the fixed blocks', async () => {
    const { editor } = await setup();

    editor.removeNodes(['start', 'settings']);

    expect(nodeIds(editor)).toEqual(['start', 'settings']);
    expect(editor.duplicateNode('start')).toBeNull();
    expect(editor.canUndo.value).toBe(false);
  });

  it('drops edges of outputs removed by an edit', async () => {
    const { editor } = await setup();
    const menu = editor.addNode('menu', { x: 0, y: 0 });
    const end = editor.addNode('end', { x: 0, y: 0 });
    const optionId = menu.data.options[0].id;
    editor.connect({
      source: menu.id,
      sourceHandle: `opt_${optionId}`,
      target: end.id,
    });

    editor.updateNodeData(menu.id, { ...menu.data, options: [] });

    expect(editor.edges.value).toEqual([]);
  });

  it('autosaves 3 seconds after the last change with the lock version', async () => {
    const { api, editor } = await setup();

    editor.addNode('end', { x: 0, y: 0 });
    await vi.advanceTimersByTimeAsync(2000);
    editor.addNode('end', { x: 0, y: 0 });
    await vi.advanceTimersByTimeAsync(2999);
    expect(api.update).not.toHaveBeenCalled();

    await vi.advanceTimersByTimeAsync(1);

    expect(api.update).toHaveBeenCalledTimes(1);
    const [id, payload] = api.update.mock.calls[0];
    expect(id).toBe(7);
    expect(payload.lock_version).toBe(3);
    expect(payload.draft_graph.nodes).toHaveLength(4);
    expect(editor.dirty.value).toBe(false);
    expect(editor.flow.value.lock_version).toBe(4);
  });

  it('stops autosaving after a conflict', async () => {
    const { api, editor } = await setup();
    api.update.mockRejectedValue({
      response: { status: 409, data: { updated_by: { id: 2, name: 'Ana' } } },
    });

    editor.addNode('end', { x: 0, y: 0 });
    await vi.advanceTimersByTimeAsync(3000);
    editor.addNode('end', { x: 0, y: 0 });
    await vi.advanceTimersByTimeAsync(3000);

    expect(editor.conflict.value).toEqual({ id: 2, name: 'Ana' });
    expect(api.update).toHaveBeenCalledTimes(1);
    expect(await editor.save()).toBe(false);
  });
});
