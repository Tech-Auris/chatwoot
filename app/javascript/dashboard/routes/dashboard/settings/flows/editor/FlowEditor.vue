<script setup>
import '@vue-flow/core/dist/style.css';
import '@vue-flow/core/dist/theme-default.css';
import '@vue-flow/minimap/dist/style.css';
import '@vue-flow/controls/dist/style.css';

import {
  computed,
  markRaw,
  nextTick,
  onBeforeUnmount,
  onMounted,
  provide,
  ref,
  watch,
} from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useBreakpoints, breakpointsTailwind } from '@vueuse/core';
import { VueFlow, Panel, useVueFlow, MarkerType } from '@vue-flow/core';
import { MiniMap } from '@vue-flow/minimap';
import { Controls, ControlButton } from '@vue-flow/controls';
import { Background } from '@vue-flow/background';
import { useAlert } from 'dashboard/composables';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAccount } from 'dashboard/composables/useAccount';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import FlowsAPI from 'dashboard/api/flows';

import {
  BLOCK_TYPES,
  NOTE_Z_INDEX,
  STICKY_SIZE,
  isFixedNode,
  isNote,
} from './blockTypes';
import { validateGraph } from './graphValidator';
import { layoutGraph } from './autoLayout';
import { useFlowEditor } from './useFlowEditor';
import { runsOnce } from './forms/shared/validators';
import { applyTriggerItem } from './triggerCatalog';
import { BLOCK_DRAG_TYPE, FLOW_EDITOR_CONTEXT } from './context';
import WarningsPopover from './WarningsPopover.vue';
import FlowTagsPopover from './FlowTagsPopover.vue';
import { allTags } from '../helpers';
import BlockPalette from './BlockPalette.vue';
import FlowAssistantPanel from './FlowAssistantPanel.vue';
import BlockPanel from './BlockPanel.vue';
import TestFlowDialog from './TestFlowDialog.vue';
import BlockNode from './nodes/BlockNode.vue';
import SecretaryNode from './nodes/SecretaryNode.vue';
import StickyNode from './nodes/StickyNode.vue';
import FlowExecutions from './executions/FlowExecutions.vue';

const VUE_FLOW_ID = 'flow-editor';
const ADD_NEXT_GAP = 80;
const DEFAULT_NODE_WIDTH = 256;

const { t, locale } = useI18n();
const route = useRoute();
const router = useRouter();
const store = useStore();

const isSmallScreen = useBreakpoints(breakpointsTailwind).smaller('lg');

const editor = useFlowEditor();
const { flow, nodes, edges, conflict, saving, dirty } = editor;

const {
  findNode,
  fitView,
  setCenter,
  screenToFlowCoordinate,
  updateNodeInternals,
} = useVueFlow(VUE_FLOW_ID);

const flowId = computed(() => route.params.flowId);

// "Editor | Execuções", kept in the URL (?tab=executions) so a reload stays put.
// The editor stays mounted behind the Executions tab, so switching back is instant.
const EXECUTIONS_TAB = 'executions';
const showExecutions = computed(() => route.query?.tab === EXECUTIONS_TAB);
const tabs = computed(() => [
  { key: 'editor', label: t('FLOW_EDITOR.TABS.EDITOR') },
  { key: EXECUTIONS_TAB, label: t('FLOW_EDITOR.TABS.EXECUTIONS') },
]);
// Opened from the Fluxos screen's "Execuções" tab: that run comes selected.
const initialExecutionId = computed(() =>
  route.query?.execution ? Number(route.query.execution) : null
);
const switchTab = ({ key }) => {
  router.replace({
    query: {
      ...route.query,
      tab: key === EXECUTIONS_TAB ? EXECUTIONS_TAB : undefined,
      execution: undefined,
    },
  });
};

const loading = ref(true);
const paletteOpen = ref(false);
const assistantOpen = ref(false);
const panelNodeId = ref(null);
const serverIssues = ref([]);
const publishing = ref(false);
const testing = ref(false);
const nameDraft = ref('');
const pendingImport = ref(null);

const canvasRef = ref(null);
const warningsRef = ref(null);
const fileInputRef = ref(null);
const testDialogRef = ref(null);
const activateDialogRef = ref(null);
const importDialogRef = ref(null);

const teams = useMapGetter('teams/getTeams');
const agents = useMapGetter('agents/getAgents');
const inboxes = useMapGetter('inboxes/getInboxes');
const allFlows = useMapGetter('flows/getFlows');
const tagSuggestions = computed(() => allTags(allFlows.value));

const referenceContext = computed(() => ({
  flow: flow.value,
  teams: teams.value,
  agents: agents.value,
  inboxes: inboxes.value,
  flows: allFlows.value,
}));

// Validation
const localValidation = computed(() =>
  validateGraph(
    { nodes: nodes.value, edges: edges.value },
    referenceContext.value
  )
);

const issueKey = issue =>
  [issue.code, issue.node_id, issue.handle, issue.field].join('|');

const issues = computed(() => {
  const local = localValidation.value.issues;
  const known = new Set(local.map(issueKey));
  const extra = serverIssues.value.filter(issue => !known.has(issueKey(issue)));
  return [...local, ...extra].sort(
    (a, b) => (a.level === 'error' ? 0 : 1) - (b.level === 'error' ? 0 : 1)
  );
});

const issuesByNode = computed(() => {
  const map = {};
  issues.value.forEach(issue => {
    // Trigger issues come without a block; they belong to the Início.
    const nodeId =
      issue.node_id || (issue.code === 'invalid_trigger' ? 'start' : null);
    (issue.node_ids || [nodeId]).filter(Boolean).forEach(id => {
      map[id] ||= { errors: 0, warnings: 0 };
      if (issue.level === 'error') map[id].errors += 1;
      else map[id].warnings += 1;
    });
  });
  return map;
});

watch([nodes, edges], () => {
  serverIssues.value = [];
});

// Canvas projection of the draft graph
const NODE_COMPONENTS = { secretary: SecretaryNode, sticky: StickyNode };
const nodeTypes = Object.fromEntries(
  Object.keys(BLOCK_TYPES).map(type => [
    type,
    markRaw(NODE_COMPONENTS[type] || BlockNode),
  ])
);

// A new flow has no gatilho yet: its Início only shows once one is picked in the "+" (like
// n8n's "Add first step"). The Configurações open from the "⋯" menu, not from the canvas.
const hasTrigger = computed(() => Boolean(flow.value?.trigger?.type));
const onCanvas = node =>
  node.type !== 'settings' && (node.type !== 'start' || hasTrigger.value);

const canvasNodes = computed(() =>
  [...nodes.value.filter(isNote), ...nodes.value.filter(n => !isNote(n))]
    .filter(onCanvas)
    .map(node => ({
      id: node.id,
      type: node.type,
      position: { ...node.position },
      data: node.data,
      selected: node.id === editor.selectedNodeId.value,
      deletable: !isFixedNode(node),
      connectable: !['settings', 'sticky'].includes(node.type),
      ...(isNote(node) && {
        width: node.data.width || STICKY_SIZE.width,
        height: node.data.height || STICKY_SIZE.height,
        zIndex: NOTE_Z_INDEX,
      }),
    }))
);

const canvasEdges = computed(() =>
  edges.value.map(edge => ({
    id: edge.id,
    source: edge.source,
    sourceHandle: edge.sourceHandle,
    target: edge.target,
    markerEnd: MarkerType.ArrowClosed,
  }))
);

// Outputs change with the data (menu options, branches): re-measure the handles.
watch(
  () => nodes.value.map(node => node.data),
  () => nextTick(() => updateNodeInternals()),
  { flush: 'post' }
);

const nodeSize = id => {
  const dimensions = findNode(id)?.dimensions;
  return dimensions?.width ? dimensions : null;
};

const onNodesChange = changes => {
  const removed = changes
    .filter(change => change.type === 'remove')
    .map(change => change.id);
  if (removed.length) editor.removeNodes(removed);
};

// Deleting a node also removes its edges: handle the node first, so the whole deletion is one
// undo step and the edge removal that follows is a no-op.
let pendingEdgeRemovals = [];
const onEdgesChange = changes => {
  const removed = changes
    .filter(change => change.type === 'remove')
    .map(change => change.id);
  if (!removed.length) return;
  if (!pendingEdgeRemovals.length) {
    queueMicrotask(() => {
      editor.removeEdges(pendingEdgeRemovals);
      pendingEdgeRemovals = [];
    });
  }
  pendingEdgeRemovals.push(...removed);
};

const onNodeDragStop = ({ nodes: dragged }) => {
  editor.moveNodes(
    dragged.map(node => ({
      id: node.id,
      position: {
        x: Math.round(node.position.x),
        y: Math.round(node.position.y),
      },
    }))
  );
};

const openPanel = id => {
  editor.select(id);
  paletteOpen.value = false;
  const node = nodes.value.find(item => item.id === id);
  if (conflict.value || isNote(node)) return;
  panelNodeId.value = id;
};

const panelNode = computed(
  () => nodes.value.find(node => node.id === panelNodeId.value) || null
);

// Forms read the live graph from `flow.draft_graph` (e.g. earlier questions for conditions).
const panelFlow = computed(() => ({
  ...flow.value,
  draft_graph: {
    nodes: nodes.value,
    edges: edges.value,
    viewport: editor.viewport.value,
  },
}));

const closePanel = () => {
  panelNodeId.value = null;
};

const onApply = payload => {
  if (payload.data) editor.updateNodeData(panelNodeId.value, payload.data);
  else editor.updateFlow(payload);
};

// "Trocar gatilho" in the Início: the "+" opens on the gatilhos only.
const pickingTrigger = ref(false);
const changeTrigger = () => {
  closePanel();
  pickingTrigger.value = true;
  paletteOpen.value = true;
};
watch(paletteOpen, open => {
  if (!open) pickingTrigger.value = false;
});

// "Excluir gatilho": the flow keeps its blocks and the gatilho's settings, without a type, so the
// "+" asks for a new one and publishing refuses it (`invalid_trigger`) until then.
const removeTrigger = () => {
  editor.updateFlow({ trigger: { ...flow.value.trigger, type: null } });
  closePanel();
};

const onDuplicate = id => {
  editor.duplicateNode(id);
  closePanel();
};

const onDelete = id => {
  editor.removeNodes([id]);
  closePanel();
};

// Adding blocks
const viewportCenter = () => {
  const rect = canvasRef.value.getBoundingClientRect();
  const point = screenToFlowCoordinate({
    x: rect.left + rect.width / 2,
    y: rect.top + rect.height / 2,
  });
  return { x: point.x - DEFAULT_NODE_WIDTH / 2, y: point.y - 60 };
};

const addBlock = type => {
  const selected = editor.selectedNode.value;
  const position = selected
    ? {
        x:
          selected.position.x +
          (nodeSize(selected.id)?.width || DEFAULT_NODE_WIDTH) +
          ADD_NEXT_GAP,
        y: selected.position.y,
      }
    : viewportCenter();
  editor.addNode(type, position, t);
  paletteOpen.value = false;
};

const focusNode = id => {
  if (id === 'settings') {
    openPanel(id);
    return;
  }
  const node = nodes.value.find(item => item.id === id);
  if (!node) return;
  editor.select(id);
  const size = nodeSize(id) || { width: DEFAULT_NODE_WIDTH, height: 140 };
  setCenter(
    node.position.x + size.width / 2,
    node.position.y + size.height / 2,
    {
      zoom: 1,
      duration: 300,
    }
  );
};

// A gatilho picked in the "+" replaces the Início's, which opens to be set up.
const setTrigger = item => {
  editor.updateFlow({ trigger: applyTriggerItem(flow.value.trigger, item) });
  paletteOpen.value = false;
  focusNode('start');
  openPanel('start');
};

const addSticky = () => {
  const rect = canvasRef.value.getBoundingClientRect();
  const point = screenToFlowCoordinate({
    x: rect.left + rect.width / 2,
    y: rect.top + rect.height / 2,
  });
  editor.addNode(
    'sticky',
    {
      x: point.x - STICKY_SIZE.width / 2,
      y: point.y - STICKY_SIZE.height / 2,
    },
    t
  );
  paletteOpen.value = false;
};

const onConnect = params =>
  editor.connect(params, { parallel: runsOnce(flow.value.trigger) });

const onPaneClick = () => {
  editor.select(null);
  paletteOpen.value = false;
};

const onDrop = event => {
  const type = event.dataTransfer.getData(BLOCK_DRAG_TYPE);
  if (!BLOCK_TYPES[type]) return;
  const point = screenToFlowCoordinate({ x: event.clientX, y: event.clientY });
  editor.addNode(type, { x: point.x - DEFAULT_NODE_WIDTH / 2, y: point.y }, t);
  paletteOpen.value = false;
};

const onDragOver = event => {
  if (event.dataTransfer.types.includes(BLOCK_DRAG_TYPE)) {
    event.dataTransfer.dropEffect = 'move';
  }
};

// AI assistant: what it sees (the draft without notes) and how a proposal lands. The proposal is
// laid out before it replaces the draft, so applying it is a single undo step.
const { currentAccount } = useAccount();
const assistantAvailable = computed(() =>
  Boolean(currentAccount.value?.flow_assistant_available)
);
const assistantGraph = computed(() => ({
  nodes: nodes.value.filter(node => node.type !== 'sticky'),
  edges: edges.value,
}));

// The OpenAI key may have been set up after the page loaded: re-read the account on open.
const toggleAssistant = () => {
  assistantOpen.value = !assistantOpen.value;
  if (assistantOpen.value && !assistantAvailable.value) {
    store.dispatch('accounts/get', { silent: true });
  }
};

const applyAssistant = async ({ graph, trigger }) => {
  const positions = layoutGraph(graph.nodes, graph.edges);
  const laidOut = graph.nodes.map(node => ({
    ...node,
    position: positions[node.id] || node.position,
  }));
  const notes = nodes.value.filter(node => node.type === 'sticky');
  editor.replaceGraph({ nodes: [...laidOut, ...notes], edges: graph.edges });
  if (trigger)
    editor.updateFlow({ trigger: { ...flow.value.trigger, ...trigger } });
  await nextTick();
  fitView({ padding: 0.2, duration: 300 });
};

// Canvas actions
const autoLayout = async () => {
  const positions = layoutGraph(nodes.value, edges.value, nodeSize);
  editor.moveNodes(
    Object.entries(positions).map(([id, position]) => ({
      id,
      position: { x: Math.round(position.x), y: Math.round(position.y) },
    }))
  );
  await nextTick();
  fitView({ padding: 0.2, duration: 300 });
};

// Opening a flow always shows the whole graph centered, not the saved corner.
let centeredOnOpen = false;
const centerOnOpen = () => {
  if (centeredOnOpen) return;
  centeredOnOpen = true;
  fitView({ padding: 0.2, maxZoom: 1 });
};

const downloadJson = (data, name) => {
  const blob = new Blob([JSON.stringify(data, null, 2)], {
    type: 'application/json',
  });
  const url = URL.createObjectURL(blob);
  const link = document.createElement('a');
  link.href = url;
  link.download = `${name || 'flow'}.json`;
  link.click();
  URL.revokeObjectURL(url);
};

const exportFlow = async () => {
  if (!(await editor.flush())) return;
  try {
    const { data } = await FlowsAPI.export(flow.value.id);
    downloadJson(data, flow.value.name);
  } catch {
    useAlert(t('FLOW_EDITOR.TOOLBAR.EXPORT_ERROR'));
  }
};

const importFlow = async file => {
  try {
    const parsed = JSON.parse(await file.text());
    if (parsed.format !== 'aurischat-flow' || !parsed.graph?.nodes) {
      throw new Error('invalid');
    }
    pendingImport.value = parsed.graph;
    importDialogRef.value.open();
  } catch {
    useAlert(t('FLOW_EDITOR.IMPORT.INVALID'));
  }
};

const onFileChange = event => {
  const [file] = event.target.files;
  if (file) importFlow(file);
  event.target.value = '';
};

// "⋯" next to the flow name
const showFlowMenu = ref(false);
const flowMenuItems = computed(() => [
  {
    label: t('FLOW_EDITOR.TOOLBAR.EXPORT'),
    action: 'export',
    icon: 'i-lucide-download',
  },
  ...(conflict.value
    ? []
    : [
        {
          label: t('FLOW_EDITOR.TOOLBAR.IMPORT'),
          action: 'import',
          icon: 'i-lucide-upload',
        },
      ]),
  // A run without conversation has no replies to wait for: nothing to set up there.
  ...(conflict.value || runsOnce(flow.value?.trigger)
    ? []
    : [
        {
          label: t('FLOW_EDITOR.TOOLBAR.SETTINGS'),
          action: 'settings',
          icon: 'i-lucide-settings-2',
        },
      ]),
]);
const onFlowMenuAction = ({ action }) => {
  showFlowMenu.value = false;
  if (action === 'export') exportFlow();
  else if (action === 'settings') openPanel('settings');
  else fileInputRef.value.click();
};

const confirmImport = async () => {
  editor.replaceGraph(pendingImport.value);
  pendingImport.value = null;
  importDialogRef.value.close();
  await nextTick();
  fitView({ padding: 0.2 });
};

// Top bar
const nextVersion = computed(
  () => (flow.value?.published_version?.number || 0) + 1
);
const STATUS_LABELS = {
  draft: () => t('FLOW_EDITOR.STATUS.DRAFT'),
  active: () => t('FLOW_EDITOR.STATUS.ACTIVE'),
  paused: () => t('FLOW_EDITOR.STATUS.PAUSED'),
  testing: () => t('FLOW_EDITOR.STATUS.TESTING'),
};
const statusLabel = computed(() => {
  const status = flow.value.archived_at
    ? t('FLOWS.STATUS.ARCHIVED')
    : STATUS_LABELS[flow.value.status]?.() || flow.value.status;
  const version = flow.value.published_version?.number;
  return version
    ? t('FLOW_EDITOR.TOP_BAR.STATUS_VERSION', { status, version })
    : status;
});
const hasChanges = computed(
  () =>
    dirty.value ||
    flow.value?.has_unpublished_changes ||
    !flow.value?.published_version
);
const savedTime = computed(() =>
  editor.savedAt.value
    ? editor.savedAt.value.toLocaleTimeString(locale.value.replace('_', '-'), {
        hour: '2-digit',
        minute: '2-digit',
      })
    : ''
);
const saveStateLabel = computed(() => {
  if (saving.value) return t('FLOW_EDITOR.TOP_BAR.SAVING');
  if (dirty.value) return t('FLOW_EDITOR.TOP_BAR.UNSAVED');
  if (flow.value?.has_unpublished_changes) {
    return t('FLOW_EDITOR.TOP_BAR.UNPUBLISHED', { time: savedTime.value });
  }
  return '';
});

const editingName = ref(false);
const nameInputRef = ref(null);

const startEditingName = async () => {
  nameDraft.value = flow.value.name;
  editingName.value = true;
  await nextTick();
  nameInputRef.value?.focus();
  nameInputRef.value?.select();
};

const cancelName = () => {
  nameDraft.value = flow.value.name;
  editingName.value = false;
};

const commitName = () => {
  if (!editingName.value) return;
  editingName.value = false;
  const name = nameDraft.value.trim();
  if (!name) {
    nameDraft.value = flow.value.name;
    return;
  }
  if (name !== flow.value.name) editor.updateFlow({ name });
};

const saveDraft = async () => {
  if (await editor.save()) useAlert(t('FLOW_EDITOR.TOP_BAR.SAVED'));
};

const reload = async () => {
  closePanel();
  await editor.load(flowId.value);
  nameDraft.value = flow.value.name;
};

const publish = async () => {
  if (localValidation.value.errors.length) {
    useAlert(t('FLOW_EDITOR.PUBLISH.HAS_ERRORS'));
    warningsRef.value?.show();
    return;
  }
  publishing.value = true;
  const wasDraft = flow.value.status === 'draft';
  try {
    if (!(await editor.flush())) return;
    const { data } = await FlowsAPI.publish(flow.value.id);
    editor.mergeFlow(data.flow);
    useAlert(
      t('FLOW_EDITOR.PUBLISH.SUCCESS', { version: data.version.number })
    );
    if (wasDraft) activateDialogRef.value.open();
  } catch (error) {
    const body = error.response?.data;
    if (error.response?.status === 422 && body?.errors) {
      serverIssues.value = [...body.errors, ...(body.warnings || [])];
      useAlert(t('FLOW_EDITOR.PUBLISH.HAS_ERRORS'));
      warningsRef.value?.show();
    } else {
      useAlert(body?.error || t('FLOW_EDITOR.PUBLISH.ERROR'));
    }
  } finally {
    publishing.value = false;
  }
};

const activate = async () => {
  try {
    const { data } = await FlowsAPI.update(flow.value.id, { status: 'active' });
    editor.mergeFlow(data);
    useAlert(t('FLOW_EDITOR.ACTIVATE.SUCCESS'));
  } catch (error) {
    useAlert(error.response?.data?.error || t('FLOW_EDITOR.ACTIVATE.ERROR'));
  } finally {
    activateDialogRef.value.close();
  }
};

// "Executar agora" of a flow that runs once for a whole list: the draft runs now, then the
// Executions tab shows it.
const runNow = async () => {
  if (!(await editor.flush())) return;
  try {
    await FlowsAPI.runNow(flow.value.id);
    useAlert(t('FLOW_EDITOR.RUN_NOW_STARTED'));
    switchTab({ key: EXECUTIONS_TAB });
  } catch (error) {
    const body = error.response?.data;
    if (body?.errors) {
      serverIssues.value = [...body.errors, ...(body.warnings || [])];
      useAlert(t('FLOW_EDITOR.PUBLISH.HAS_ERRORS'));
      warningsRef.value?.show();
    } else {
      useAlert(body?.error || t('FLOW_EDITOR.RUN_NOW_ERROR'));
    }
  }
};

provide(FLOW_EDITOR_CONTEXT, {
  edges,
  issuesByNode,
  referenceContext,
  runNow: () => runNow(),
  noteActions: {
    update: editor.updateNodeData,
    resize: editor.resizeNode,
    remove: id => editor.removeNodes([id]),
  },
});

// Test
const testInboxIds = computed(() => {
  const trigger = flow.value?.trigger || {};
  const startsOnMessage = ['conversation_started', 'keyword'].includes(
    trigger.type
  );
  if (!startsOnMessage || trigger.inbox_scope !== 'selected') {
    return null;
  }
  return trigger.inbox_ids?.length ? trigger.inbox_ids : null;
});

const openTest = async () => {
  if (!(await editor.flush())) return;
  testDialogRef.value.open();
};

const runTest = async conversation => {
  if (!conversation) return;
  testing.value = true;
  try {
    await FlowsAPI.test(flow.value.id, conversation.id);
    useAlert(t('FLOW_EDITOR.TEST.SUCCESS', { id: conversation.id }));
    testDialogRef.value.close();
  } catch (error) {
    useAlert(error.response?.data?.error || t('FLOW_EDITOR.TEST.ERROR'));
  } finally {
    testing.value = false;
  }
};

const goBack = () => router.push({ name: 'flows_list' });

watch(editor.saveError, error => {
  if (error) useAlert(t('FLOW_EDITOR.TOP_BAR.SAVE_ERROR'));
});

useKeyboardEvents({
  '$mod+KeyZ': event => {
    if (showExecutions.value) return;
    event.preventDefault();
    editor.undo();
  },
  '$mod+Shift+KeyZ': event => {
    if (showExecutions.value) return;
    event.preventDefault();
    editor.redo();
  },
});

onMounted(async () => {
  store.dispatch('teams/get');
  store.dispatch('agents/get');
  store.dispatch('flows/get');
  store.dispatch('flows/getVariables');
  try {
    await editor.load(flowId.value);
    nameDraft.value = flow.value.name;
  } catch {
    useAlert(t('FLOW_EDITOR.LOAD_ERROR'));
    goBack();
  } finally {
    loading.value = false;
  }
});

onBeforeUnmount(() => {
  editor.flush();
  editor.dispose();
});
</script>

<template>
  <div
    v-if="isSmallScreen"
    class="flex flex-col items-center justify-center w-full h-full min-h-0 gap-4 p-6 text-center bg-n-background"
  >
    <span class="size-10 i-lucide-monitor text-n-slate-10" />
    <p class="mb-0 text-base text-n-slate-12">
      {{ t('FLOW_EDITOR.SMALL_SCREEN') }}
    </p>
    <Button
      faded
      slate
      icon="i-lucide-arrow-left"
      :label="t('FLOW_EDITOR.BACK')"
      @click="goBack"
    />
  </div>

  <div
    v-else-if="loading || !flow"
    class="flex items-center justify-center w-full h-full min-h-0 bg-n-background"
  >
    <Spinner />
  </div>

  <div v-else class="flex flex-col w-full h-full min-h-0 bg-n-background">
    <header
      class="relative z-10 flex flex-col px-4 py-3 border-b border-n-weak bg-n-solid-1"
    >
      <div class="flex items-center gap-4">
        <Button
          ghost
          slate
          sm
          icon="i-lucide-arrow-left"
          :label="t('FLOW_EDITOR.BACK')"
          @click="goBack"
        />
        <div class="flex flex-col flex-1 min-w-0">
          <div class="flex items-center min-w-0 gap-2">
            <!-- The name reads as text; a click turns it into a field sized to it (like n8n). -->
            <div v-if="editingName" class="inline-grid min-w-0 max-w-md">
              <span
                class="invisible col-start-1 row-start-1 px-1.5 py-0.5 text-sm font-medium truncate whitespace-pre border border-transparent"
              >
                {{ nameDraft || ' ' }}
              </span>
              <input
                ref="nameInputRef"
                v-model="nameDraft"
                type="text"
                :aria-label="t('FLOW_EDITOR.TOP_BAR.NAME')"
                class="w-full min-w-0 col-start-1 row-start-1 px-1.5 py-0.5 text-sm font-medium border rounded-md outline-none reset-base bg-n-solid-1 border-n-brand text-n-slate-12"
                @blur="commitName"
                @keydown.enter="$event.target.blur()"
                @keydown.esc="cancelName"
              />
            </div>
            <button
              v-else
              type="button"
              class="min-w-0 px-1.5 py-0.5 text-sm font-medium truncate border border-transparent rounded-md max-w-md text-n-slate-12 hover:bg-n-alpha-2 disabled:hover:bg-transparent"
              :title="t('FLOW_EDITOR.TOP_BAR.RENAME')"
              :disabled="Boolean(conflict)"
              @click="startEditingName"
            >
              {{ flow.name }}
            </button>
            <div
              v-on-clickaway="() => (showFlowMenu = false)"
              class="relative flex items-center"
            >
              <Button
                ghost
                slate
                xs
                icon="i-lucide-ellipsis"
                :title="t('FLOW_EDITOR.TOP_BAR.MORE')"
                @click="showFlowMenu = !showFlowMenu"
              />
              <DropdownMenu
                v-if="showFlowMenu"
                :menu-items="flowMenuItems"
                class="mt-1 ltr:left-0 rtl:right-0 top-full w-60"
                @action="onFlowMenuAction"
              />
            </div>
            <FlowTagsPopover
              :model-value="flow.tags || []"
              :suggestions="tagSuggestions"
              :disabled="Boolean(conflict)"
              @update:model-value="tags => editor.updateFlow({ tags })"
            />
            <input
              ref="fileInputRef"
              type="file"
              accept="application/json,.json"
              class="hidden"
              @change="onFileChange"
            />
          </div>
        </div>
        <div v-show="!showExecutions">
          <WarningsPopover
            ref="warningsRef"
            :issues="issues"
            :nodes="nodes"
            @select="focusNode"
          />
        </div>
        <Button
          v-if="hasTrigger && !runsOnce(flow.trigger)"
          faded
          slate
          sm
          icon="i-lucide-flask-conical"
          :label="t('FLOW_EDITOR.TOP_BAR.TEST')"
          :disabled="Boolean(conflict)"
          @click="openTest"
        />
        <Button
          faded
          slate
          sm
          icon="i-lucide-save"
          :label="t('FLOW_EDITOR.TOP_BAR.SAVE_DRAFT')"
          :is-loading="saving"
          :disabled="Boolean(conflict) || !dirty"
          @click="saveDraft"
        />
        <Button
          sm
          icon="i-lucide-rocket"
          :label="t('FLOW_EDITOR.TOP_BAR.PUBLISH', { version: nextVersion })"
          :is-loading="publishing"
          :disabled="Boolean(conflict) || !hasChanges"
          @click="publish"
        />
      </div>
      <!-- Sits on the line between the top bar and the canvas. -->
      <div
        class="absolute bottom-0 -translate-x-1/2 translate-y-1/2 left-1/2"
        data-test="flow-editor-tabs"
      >
        <div
          class="p-0.5 border shadow-sm rounded-[10px] border-n-weak bg-n-solid-2"
        >
          <TabBar
            :tabs="tabs"
            :initial-active-tab="showExecutions ? 1 : 0"
            @tab-changed="switchTab"
          />
        </div>
      </div>
    </header>

    <FlowExecutions
      v-if="showExecutions"
      :flow-id="flow.id"
      :initial-execution-id="initialExecutionId"
    />
    <div v-show="!showExecutions" class="flex flex-1 min-h-0">
      <div
        ref="canvasRef"
        class="relative flex-1 min-w-0 bg-n-slate-4"
        @dragover.prevent="onDragOver"
        @drop.prevent="onDrop"
      >
        <VueFlow
          :id="VUE_FLOW_ID"
          :nodes="canvasNodes"
          :edges="canvasEdges"
          :node-types="nodeTypes"
          :default-viewport="editor.viewport.value"
          :delete-key-code="['Delete', 'Backspace']"
          :nodes-draggable="!conflict"
          :nodes-connectable="!conflict"
          :min-zoom="0.2"
          :max-zoom="2"
          class="w-full h-full"
          @nodes-change="onNodesChange"
          @edges-change="onEdgesChange"
          @connect="onConnect"
          @node-drag-stop="onNodeDragStop"
          @node-click="({ node }) => openPanel(node.id)"
          @pane-click="onPaneClick"
          @nodes-initialized="centerOnOpen"
          @viewport-change-end="editor.setViewport"
        >
          <Background :gap="20" />
          <MiniMap
            pannable
            zoomable
            class="overflow-hidden border rounded-lg border-n-weak !bg-n-solid-2 [&_.vue-flow__minimap-mask]:fill-n-alpha-black2 [&_.vue-flow__minimap-node]:fill-n-slate-6"
          />
          <Controls :show-interactive="false">
            <ControlButton
              :title="t('FLOW_EDITOR.TOOLBAR.LAYOUT')"
              :disabled="Boolean(conflict)"
              @click="autoLayout"
            >
              <span class="i-lucide-brush-cleaning size-3.5" />
            </ControlButton>
          </Controls>
          <Panel position="top-left" class="flex items-center gap-1">
            <Button
              faded
              slate
              xs
              icon="i-lucide-undo-2"
              :title="t('FLOW_EDITOR.TOOLBAR.UNDO_SHORTCUT')"
              :disabled="Boolean(conflict) || !editor.canUndo.value"
              @click="editor.undo"
            />
            <Button
              faded
              slate
              xs
              icon="i-lucide-redo-2"
              :title="t('FLOW_EDITOR.TOOLBAR.REDO_SHORTCUT')"
              :disabled="Boolean(conflict) || !editor.canRedo.value"
              @click="editor.redo"
            />
            <div
              class="flex items-center min-w-0 gap-2 ms-2 text-xs text-n-slate-11"
            >
              <span class="shrink-0">{{ statusLabel }}</span>
              <template v-if="conflict">
                <span class="rounded-full size-1 bg-n-slate-8 shrink-0" />
                <span class="truncate text-n-ruby-11">
                  {{
                    t('FLOW_EDITOR.TOP_BAR.CONFLICT', {
                      name: conflict.name || t('FLOW_EDITOR.TOP_BAR.SOMEONE'),
                    })
                  }}
                </span>
                <Button
                  link
                  ruby
                  xs
                  :label="t('FLOW_EDITOR.TOP_BAR.RELOAD')"
                  @click="reload"
                />
              </template>
              <template v-else-if="saveStateLabel">
                <span class="rounded-full size-1 bg-n-slate-8 shrink-0" />
                <span class="truncate">{{ saveStateLabel }}</span>
              </template>
            </div>
          </Panel>
          <Panel
            v-if="!conflict"
            position="top-right"
            class="flex flex-col gap-2"
          >
            <Button
              faded
              slate
              sm
              icon="i-lucide-plus"
              :title="t('FLOW_EDITOR.TOOLBAR.ADD_BLOCK')"
              @click="paletteOpen = !paletteOpen"
            />
            <Button
              faded
              slate
              sm
              icon="i-lucide-sticky-note"
              :title="t('FLOW_EDITOR.TOOLBAR.ADD_STICKY')"
              @click="addSticky"
            />
            <Button
              faded
              :slate="!assistantOpen"
              sm
              icon="i-lucide-sparkles"
              data-test="assistant-toggle"
              :title="t('FLOW_EDITOR.ASSISTANT.OPEN')"
              @click="toggleAssistant"
            />
          </Panel>
        </VueFlow>
        <div
          v-if="!hasTrigger && !conflict"
          class="absolute inset-0 flex items-center justify-center pointer-events-none"
        >
          <button
            type="button"
            class="flex flex-col items-center gap-3 !p-4 pointer-events-auto !rounded-xl group"
            data-test="first-step"
            @click="paletteOpen = true"
          >
            <span
              class="flex items-center justify-center border-2 border-dashed size-24 rounded-2xl border-n-slate-8 bg-n-solid-1/60 group-hover:border-n-brand group-hover:text-n-brand text-n-slate-10"
            >
              <span class="i-lucide-plus size-8" />
            </span>
            <span class="text-sm font-medium text-n-slate-12">
              {{ t('FLOW_EDITOR.FIRST_STEP.TITLE') }}
            </span>
            <span class="max-w-60 text-xs text-n-slate-11">
              {{ t('FLOW_EDITOR.FIRST_STEP.HINT') }}
            </span>
          </button>
        </div>
        <BlockPalette
          v-if="paletteOpen && !conflict"
          class="absolute inset-y-0 z-10 shadow-lg end-0"
          :runs-once="runsOnce(flow.trigger)"
          :triggers-only="!hasTrigger || pickingTrigger"
          @add="addBlock"
          @trigger="setTrigger"
          @close="paletteOpen = false"
        />
      </div>
      <FlowAssistantPanel
        v-show="assistantOpen && !conflict"
        :flow-id="flow.id"
        :graph="assistantGraph"
        :trigger="flow.trigger"
        :available="assistantAvailable"
        @apply="applyAssistant"
        @close="assistantOpen = false"
      />
    </div>

    <BlockPanel
      v-if="panelNode && !showExecutions"
      :key="panelNode.id"
      :node="panelNode"
      :flow="panelFlow"
      @apply="onApply"
      @change-trigger="changeTrigger"
      @remove-trigger="removeTrigger"
      @duplicate="onDuplicate"
      @delete="onDelete"
      @close="closePanel"
    />

    <TestFlowDialog
      ref="testDialogRef"
      :inbox-ids="testInboxIds"
      :is-loading="testing"
      @confirm="runTest"
    />

    <Dialog
      ref="activateDialogRef"
      :title="t('FLOW_EDITOR.ACTIVATE.TITLE')"
      :description="t('FLOW_EDITOR.ACTIVATE.DESCRIPTION')"
      :confirm-button-label="t('FLOW_EDITOR.ACTIVATE.CONFIRM')"
      :cancel-button-label="t('FLOW_EDITOR.ACTIVATE.CANCEL')"
      @confirm="activate"
    />

    <Dialog
      ref="importDialogRef"
      type="alert"
      :title="t('FLOW_EDITOR.IMPORT.TITLE')"
      :description="t('FLOW_EDITOR.IMPORT.DESCRIPTION')"
      :confirm-button-label="t('FLOW_EDITOR.IMPORT.CONFIRM')"
      @confirm="confirmImport"
      @close="pendingImport = null"
    />
  </div>
</template>
