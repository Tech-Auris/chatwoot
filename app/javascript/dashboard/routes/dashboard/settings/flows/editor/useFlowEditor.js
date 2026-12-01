import { computed, ref } from 'vue';
import FlowsAPI from 'dashboard/api/flows';
import { getBlockType, isFixedNode, outputsFor } from './blockTypes';
import { edgeId, nodeId } from './ids';

export const HISTORY_LIMIT = 50;
export const AUTOSAVE_DELAY = 3000;
const DUPLICATE_OFFSET = 40;

const clone = value => JSON.parse(JSON.stringify(value));

/**
 * Editor state for one flow: the draft graph, selection, undo/redo history (graph only, up to
 * HISTORY_LIMIT states) and autosave. The canvas is a projection of `nodes`/`edges`; every
 * change goes through the mutations below so history and autosave stay consistent.
 * A 409 on save stores who changed the flow in `conflict` and stops autosaving for good.
 */
export function useFlowEditor({
  api = FlowsAPI,
  autosaveDelay = AUTOSAVE_DELAY,
} = {}) {
  const flow = ref(null);
  const nodes = ref([]);
  const edges = ref([]);
  const viewport = ref({ x: 0, y: 0, zoom: 1 });
  const selectedNodeId = ref(null);

  const past = ref([]);
  const future = ref([]);

  const dirty = ref(false);
  const saving = ref(false);
  const savedAt = ref(null);
  const conflict = ref(null);
  const saveError = ref(null);

  let revision = 0;
  let timer = null;
  let savePromise = null;

  const canUndo = computed(() => past.value.length > 0);
  const canRedo = computed(() => future.value.length > 0);
  const selectedNode = computed(
    () => nodes.value.find(node => node.id === selectedNodeId.value) || null
  );

  const snapshot = () => clone({ nodes: nodes.value, edges: edges.value });

  const restore = state => {
    nodes.value = state.nodes;
    edges.value = state.edges;
    if (!nodes.value.some(node => node.id === selectedNodeId.value)) {
      selectedNodeId.value = null;
    }
  };

  const clearTimer = () => {
    clearTimeout(timer);
    timer = null;
  };

  const applySaved = data => {
    flow.value = { ...flow.value, ...data };
    savedAt.value = new Date();
  };

  const save = async () => {
    if (!flow.value || conflict.value) return false;
    if (savePromise) {
      await savePromise;
      return dirty.value ? save() : true;
    }
    clearTimer();
    const savingRevision = revision;
    saving.value = true;
    saveError.value = null;
    const payload = {
      name: flow.value.name,
      tags: flow.value.tags || [],
      trigger: flow.value.trigger,
      settings: flow.value.settings,
      draft_graph: {
        nodes: nodes.value,
        edges: edges.value,
        viewport: viewport.value,
      },
      lock_version: flow.value.lock_version,
    };
    savePromise = api.update(flow.value.id, payload);
    try {
      const { data } = await savePromise;
      applySaved({
        lock_version: data.lock_version,
        has_unpublished_changes: data.has_unpublished_changes,
        updated_at: data.updated_at,
        updated_by: data.updated_by,
      });
      if (revision === savingRevision) dirty.value = false;
      return true;
    } catch (error) {
      if (error.response?.status === 409) {
        conflict.value = error.response.data?.updated_by || {};
      } else {
        saveError.value = error;
      }
      return false;
    } finally {
      saving.value = false;
      savePromise = null;
    }
  };

  const scheduleSave = () => {
    if (conflict.value) return;
    clearTimer();
    timer = setTimeout(save, autosaveDelay);
  };

  const touch = () => {
    revision += 1;
    dirty.value = true;
    scheduleSave();
  };

  // Records the current graph for undo, then applies `change` (which replaces nodes/edges).
  const commit = change => {
    past.value = [...past.value, snapshot()].slice(-HISTORY_LIMIT);
    future.value = [];
    change();
    touch();
  };

  const undo = () => {
    if (!canUndo.value) return;
    future.value = [...future.value, snapshot()];
    restore(past.value[past.value.length - 1]);
    past.value = past.value.slice(0, -1);
    touch();
  };

  const redo = () => {
    if (!canRedo.value) return;
    past.value = [...past.value, snapshot()].slice(-HISTORY_LIMIT);
    restore(future.value[future.value.length - 1]);
    future.value = future.value.slice(0, -1);
    touch();
  };

  const setGraph = graph => {
    nodes.value = clone(graph?.nodes || []);
    edges.value = clone(graph?.edges || []);
    viewport.value = graph?.viewport || { x: 0, y: 0, zoom: 1 };
  };

  const load = async flowId => {
    clearTimer();
    const { data } = await api.show(flowId);
    flow.value = data;
    setGraph(data.draft_graph);
    past.value = [];
    future.value = [];
    selectedNodeId.value = null;
    dirty.value = false;
    conflict.value = null;
    savedAt.value = data.updated_at ? new Date(data.updated_at * 1000) : null;
    return data;
  };

  const select = id => {
    selectedNodeId.value = id;
  };

  const addNode = (type, position, t = key => key) => {
    const node = {
      id: nodeId(),
      type,
      position: { x: Math.round(position.x), y: Math.round(position.y) },
      data: getBlockType(type).defaultData(t),
    };
    commit(() => {
      nodes.value = [...nodes.value, node];
    });
    selectedNodeId.value = node.id;
    return node;
  };

  // Drops edges whose source handle no longer exists (e.g. a removed menu option).
  const pruneEdges = (nextNodes, nextEdges) => {
    const handles = new Map(
      nextNodes.map(node => [
        node.id,
        new Set(outputsFor(node).map(output => output.handle)),
      ])
    );
    return nextEdges.filter(
      edge =>
        handles.get(edge.source)?.has(edge.sourceHandle) &&
        handles.has(edge.target)
    );
  };

  const updateNodeData = (id, data) => {
    commit(() => {
      nodes.value = nodes.value.map(node =>
        node.id === id ? { ...node, data: clone(data) } : node
      );
      edges.value = pruneEdges(nodes.value, edges.value);
    });
  };

  const removeNodes = ids => {
    const removable = ids.filter(id => {
      const node = nodes.value.find(item => item.id === id);
      return node && !isFixedNode(node);
    });
    if (!removable.length) return;
    commit(() => {
      nodes.value = nodes.value.filter(node => !removable.includes(node.id));
      edges.value = edges.value.filter(
        edge =>
          !removable.includes(edge.source) && !removable.includes(edge.target)
      );
    });
    if (removable.includes(selectedNodeId.value)) selectedNodeId.value = null;
  };

  const duplicateNode = id => {
    const source = nodes.value.find(node => node.id === id);
    if (!source || isFixedNode(source)) return null;
    const copy = {
      ...clone(source),
      id: nodeId(),
      position: {
        x: source.position.x + DUPLICATE_OFFSET,
        y: source.position.y + DUPLICATE_OFFSET,
      },
    };
    commit(() => {
      nodes.value = [...nodes.value, copy];
    });
    selectedNodeId.value = copy.id;
    return copy;
  };

  const moveNodes = moves => {
    const changed = moves.filter(({ id, position }) => {
      const node = nodes.value.find(item => item.id === id);
      return (
        node &&
        (node.position.x !== position.x || node.position.y !== position.y)
      );
    });
    if (!changed.length) return;
    const byId = new Map(changed.map(move => [move.id, move.position]));
    commit(() => {
      nodes.value = nodes.value.map(node =>
        byId.has(node.id)
          ? { ...node, position: { ...byId.get(node.id) } }
          : node
      );
    });
  };

  // A resized note: its size lives in `data`, and resizing from the top/left also moves it.
  const resizeNode = (id, { width, height, position }) => {
    commit(() => {
      nodes.value = nodes.value.map(node =>
        node.id === id
          ? { ...node, position, data: { ...node.data, width, height } }
          : node
      );
    });
  };

  // One edge per (source, sourceHandle): connecting again replaces it. With `parallel` (a
  // "Uma execução só" flow) an output can lead to several blocks: connecting adds a path.
  const connect = (
    { source, sourceHandle, target },
    { parallel = false } = {}
  ) => {
    const targetNode = nodes.value.find(node => node.id === target);
    if (!targetNode || !getBlockType(targetNode.type)?.hasTarget) return;
    const fromOutput = edges.value.filter(
      edge => edge.source === source && edge.sourceHandle === sourceHandle
    );
    if (fromOutput.some(edge => edge.target === target)) return;
    const replaced = parallel ? [] : fromOutput;
    commit(() => {
      edges.value = [
        ...edges.value.filter(edge => !replaced.includes(edge)),
        { id: edgeId(), source, sourceHandle, target },
      ];
    });
  };

  const removeEdges = ids => {
    if (!edges.value.some(edge => ids.includes(edge.id))) return;
    commit(() => {
      edges.value = edges.value.filter(edge => !ids.includes(edge.id));
    });
  };

  const replaceGraph = graph => {
    commit(() => {
      nodes.value = clone(graph.nodes || []);
      edges.value = clone(graph.edges || []);
    });
    selectedNodeId.value = null;
  };

  // Flow fields outside the graph (name, trigger, settings): autosaved, not part of undo.
  const updateFlow = fields => {
    flow.value = { ...flow.value, ...clone(fields) };
    touch();
  };

  // Server responses (publish, status change) that don't touch the draft.
  const mergeFlow = data => {
    const { draft_graph: _draftGraph, ...rest } = data;
    flow.value = { ...flow.value, ...rest };
  };

  const setViewport = value => {
    viewport.value = value;
  };

  const flush = () => (dirty.value ? save() : Promise.resolve(true));

  const dispose = () => clearTimer();

  return {
    flow,
    nodes,
    edges,
    viewport,
    selectedNodeId,
    selectedNode,
    dirty,
    saving,
    savedAt,
    conflict,
    saveError,
    canUndo,
    canRedo,
    load,
    save,
    flush,
    dispose,
    select,
    undo,
    redo,
    addNode,
    updateNodeData,
    removeNodes,
    duplicateNode,
    resizeNode,
    moveNodes,
    connect,
    removeEdges,
    replaceGraph,
    updateFlow,
    mergeFlow,
    setViewport,
  };
}
