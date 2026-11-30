<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Popover from 'dashboard/components-next/popover/Popover.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { getBlockType, outputsFor } from './blockTypes';

const props = defineProps({
  issues: { type: Array, required: true },
  nodes: { type: Array, required: true },
});

const emit = defineEmits(['select']);

const { t, te } = useI18n();
const popoverRef = ref(null);

const nodesById = computed(
  () => new Map(props.nodes.map(node => [node.id, node]))
);

// Trigger issues come without a block; they belong to the Início.
const nodeIdOf = issue =>
  issue.node_id || (issue.code === 'invalid_trigger' ? 'start' : null);
const errorCount = computed(
  () => props.issues.filter(issue => issue.level === 'error').length
);

const buttonColor = computed(() => {
  if (errorCount.value) return 'ruby';
  return props.issues.length ? 'amber' : 'slate';
});

const blockLabel = node => {
  if (!node) return t('FLOW_EDITOR.ISSUES.FLOW');
  const block = getBlockType(node.type);
  return node.data?.name || (block ? t(block.labelKey) : node.type);
};

const outputLabel = (node, handle) => {
  const output = node && outputsFor(node).find(item => item.handle === handle);
  if (!output) return handle;
  return output.label || t(output.labelKey, output.labelParams || {});
};

const fieldLabel = field => {
  const key = `FLOW_EDITOR.FIELDS.${String(field).toUpperCase()}`;
  return te(key) ? t(key) : field;
};

const triggerMessage = ({ field, kind }) => {
  const key = `FLOW_EDITOR.ISSUES.INVALID_TRIGGER.${String(field).replace('.', '_').toUpperCase()}`;
  const message = te(key) ? t(key) : t('FLOW_EDITOR.ISSUES.UNKNOWN');
  return kind ? `${message}: ${kind}` : message;
};

const messageOf = issue => {
  if (issue.code === 'invalid_trigger') return triggerMessage(issue);
  const node = nodesById.value.get(issue.node_id);
  const key = `FLOW_EDITOR.ISSUES.${String(issue.code).toUpperCase()}`;
  const params = {
    output: outputLabel(node, issue.handle),
    field: fieldLabel(issue.field),
  };
  return te(key) ? t(key, params) : t('FLOW_EDITOR.ISSUES.UNKNOWN');
};

const rows = computed(() =>
  props.issues.map((issue, index) => ({
    key: `${issue.code}-${issue.node_id}-${issue.handle}-${issue.field}-${index}`,
    issue,
    block: blockLabel(nodesById.value.get(nodeIdOf(issue))),
    message: messageOf(issue),
  }))
);

const onSelect = (issue, hide) => {
  const nodeId = nodeIdOf(issue);
  if (nodeId) emit('select', nodeId);
  hide();
};

defineExpose({ show: () => popoverRef.value?.show() });
</script>

<template>
  <Popover ref="popoverRef" align="end">
    <Button
      size="sm"
      :variant="issues.length ? 'faded' : 'ghost'"
      :color="buttonColor"
      icon="i-lucide-triangle-alert"
      :label="t('FLOW_EDITOR.TOOLBAR.WARNINGS', { count: issues.length })"
    />
    <template #content="{ hide }">
      <div class="flex flex-col w-96 max-h-[28rem]">
        <p v-if="!rows.length" class="px-4 py-3 mb-0 text-sm text-n-slate-11">
          {{ t('FLOW_EDITOR.ISSUES.NONE') }}
        </p>
        <button
          v-for="row in rows"
          :key="row.key"
          type="button"
          class="flex items-start gap-2 px-4 py-2 text-start hover:bg-n-alpha-2"
          :class="{ 'cursor-default': !nodeIdOf(row.issue) }"
          @click="onSelect(row.issue, hide)"
        >
          <span
            class="mt-0.5 size-4 shrink-0"
            :class="
              row.issue.level === 'error'
                ? 'i-lucide-circle-x text-n-ruby-9'
                : 'i-lucide-triangle-alert text-n-amber-9'
            "
          />
          <span class="flex flex-col min-w-0">
            <span class="text-sm font-medium truncate text-n-slate-12">
              {{ row.block }}
            </span>
            <span class="text-sm text-n-slate-11">{{ row.message }}</span>
          </span>
        </button>
      </div>
    </template>
  </Popover>
</template>
