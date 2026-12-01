<script setup>
import { computed, inject } from 'vue';
import { useI18n } from 'vue-i18n';
import { Handle, Position } from '@vue-flow/core';
import { FLOW_EDITOR_CONTEXT } from '../context';

const props = defineProps({
  nodeId: { type: String, required: true },
  outputs: { type: Array, required: true },
});

const { t } = useI18n();
const { edges } = inject(FLOW_EDITOR_CONTEXT);

const connectedHandles = computed(
  () =>
    new Set(
      edges.value
        .filter(edge => edge.source === props.nodeId)
        .map(edge => edge.sourceHandle)
    )
);

const handleClass = output => {
  if (connectedHandles.value.has(output.handle)) return '!bg-n-brand';
  return output.optional ? '!bg-n-slate-7' : '!bg-n-slate-9';
};

const labelOf = output =>
  output.label || t(output.labelKey, output.labelParams || {});
</script>

<template>
  <div v-if="outputs.length" class="flex flex-col py-1 border-t border-n-weak">
    <div
      v-for="output in outputs"
      :key="output.handle"
      class="relative flex flex-col items-end justify-center py-1 min-h-7 ps-3 pe-4"
    >
      <span class="max-w-full text-xs truncate text-n-slate-12">
        {{ labelOf(output) }}
      </span>
      <span
        v-if="output.hintKey && !connectedHandles.has(output.handle)"
        class="max-w-full italic truncate text-xxs text-n-slate-10"
      >
        {{ t(output.hintKey) }}
      </span>
      <Handle
        :id="output.handle"
        type="source"
        :position="Position.Right"
        class="!size-3 !border-2 !border-n-solid-1"
        :class="handleClass(output)"
      />
    </div>
  </div>
</template>
