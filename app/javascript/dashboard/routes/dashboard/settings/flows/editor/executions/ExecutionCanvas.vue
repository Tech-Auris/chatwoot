<script setup>
import { computed, inject, markRaw, provide } from 'vue';
import { VueFlow, useVueFlow, MarkerType } from '@vue-flow/core';
import { Controls } from '@vue-flow/controls';
import { Background } from '@vue-flow/background';
import { BLOCK_TYPES, NOTE_Z_INDEX, STICKY_SIZE, isNote } from '../blockTypes';
import { FLOW_EDITOR_CONTEXT } from '../context';
import BlockNode from '../nodes/BlockNode.vue';
import SecretaryNode from '../nodes/SecretaryNode.vue';
import StickyNode from '../nodes/StickyNode.vue';

// Read-only picture of the graph a run used, with the path it took. Mounted
// once per execution (keyed by the parent), so each run starts centered.
const props = defineProps({
  graph: { type: Object, required: true },
  visited: { type: Set, required: true },
  failed: { type: Set, required: true },
  current: { type: String, default: null },
  focusedNodeId: { type: String, default: null },
});

const VUE_FLOW_ID = 'flow-executions';
const DEFAULT_NODE_SIZE = { width: 256, height: 140 };

const { fitView, findNode, setCenter } = useVueFlow(VUE_FLOW_ID);

const graphEdges = computed(() => props.graph.edges || []);

// The block components read the editor context: give them this graph's edges
// and no validation issues, keeping the editor's names (teams, inboxes…).
const editorContext = inject(FLOW_EDITOR_CONTEXT);
provide(FLOW_EDITOR_CONTEXT, {
  edges: graphEdges,
  issuesByNode: computed(() => ({})),
  referenceContext: editorContext.referenceContext,
});

const NODE_COMPONENTS = { secretary: SecretaryNode, sticky: StickyNode };
const nodeTypes = Object.fromEntries(
  Object.keys(BLOCK_TYPES).map(type => [
    type,
    markRaw(NODE_COMPONENTS[type] || BlockNode),
  ])
);

const nodeClass = node => {
  if (isNote(node)) return '';
  if (props.failed.has(node.id)) return 'rounded-xl ring-4 ring-n-ruby-9';
  if (node.id === props.current) {
    return 'rounded-xl ring-4 ring-n-blue-9 animate-pulse';
  }
  if (props.visited.has(node.id)) return 'rounded-xl ring-2 ring-n-teal-9';
  return 'opacity-40';
};

const canvasNodes = computed(() => {
  // The Configurações are not on the canvas (the editor's "⋯" menu).
  const nodes = (props.graph.nodes || []).filter(
    node => node.type !== 'settings'
  );
  return [...nodes.filter(isNote), ...nodes.filter(n => !isNote(n))].map(
    node => ({
      id: node.id,
      type: node.type,
      position: { ...node.position },
      data: node.data,
      class: nodeClass(node),
      selected: node.id === props.focusedNodeId,
      ...(isNote(node) && {
        width: node.data.width || STICKY_SIZE.width,
        height: node.data.height || STICKY_SIZE.height,
        zIndex: NOTE_Z_INDEX,
      }),
    })
  );
});

const canvasEdges = computed(() =>
  graphEdges.value.map(edge => ({
    id: edge.id,
    source: edge.source,
    sourceHandle: edge.sourceHandle,
    target: edge.target,
    markerEnd: MarkerType.ArrowClosed,
    animated: props.visited.has(edge.source) && props.visited.has(edge.target),
  }))
);

// Only the first measure: a refresh of the same run keeps the user's pan/zoom.
let centered = false;
const center = () => {
  if (centered) return;
  centered = true;
  fitView({ padding: 0.2, maxZoom: 1 });
};

const focusNode = id => {
  const node = findNode(id);
  if (!node) return;
  const size = node.dimensions?.width ? node.dimensions : DEFAULT_NODE_SIZE;
  setCenter(
    node.position.x + size.width / 2,
    node.position.y + size.height / 2,
    { zoom: 1, duration: 300 }
  );
};

defineExpose({ focusNode });
</script>

<template>
  <VueFlow
    :id="VUE_FLOW_ID"
    :nodes="canvasNodes"
    :edges="canvasEdges"
    :node-types="nodeTypes"
    :nodes-draggable="false"
    :nodes-connectable="false"
    :elements-selectable="false"
    :delete-key-code="null"
    :min-zoom="0.2"
    :max-zoom="2"
    class="w-full h-full"
    @nodes-initialized="center"
  >
    <Background :gap="20" />
    <Controls :show-interactive="false" />
  </VueFlow>
</template>
