<script setup>
import { computed, inject } from 'vue';
import { useI18n } from 'vue-i18n';
import { Handle, Position } from '@vue-flow/core';
import { getBlockType, outputsFor } from '../blockTypes';
import { FLOW_EDITOR_CONTEXT } from '../context';
import NodeOutputs from './NodeOutputs.vue';

const props = defineProps({
  id: { type: String, required: true },
  data: { type: Object, default: () => ({}) },
  selected: { type: Boolean, default: false },
});

defineOptions({ inheritAttrs: false });

const { t } = useI18n();
const { issuesByNode } = inject(FLOW_EDITOR_CONTEXT);

const block = getBlockType('secretary');
const outputs = computed(() =>
  outputsFor({ type: 'secretary', data: props.data })
);
const issues = computed(() => issuesByNode.value[props.id]);
</script>

<template>
  <div
    class="relative border shadow-sm w-64 rounded-xl bg-n-violet-2"
    :class="
      selected ? 'border-n-brand ring-2 ring-n-brand/30' : 'border-n-violet-7'
    "
  >
    <Handle
      type="target"
      :position="Position.Left"
      class="!size-3 !border-2 !border-n-solid-1 !bg-n-violet-9"
    />
    <div class="flex items-start gap-2 px-3 pt-3">
      <span
        class="flex items-center justify-center rounded-lg size-8 shrink-0 bg-n-violet-9"
      >
        <span class="text-white size-4" :class="block.icon" />
      </span>
      <div class="flex-1 min-w-0">
        <p class="mb-0 text-sm font-medium text-n-violet-11">
          {{ t(block.labelKey) }}
        </p>
        <p v-if="data.name" class="mb-0 text-xs truncate text-n-slate-12">
          {{ data.name }}
        </p>
      </div>
      <span
        v-if="issues"
        class="size-4 shrink-0 i-lucide-triangle-alert"
        :class="issues.errors ? 'text-n-ruby-9' : 'text-n-amber-9'"
      />
    </div>
    <p class="px-3 pt-1 pb-3 mb-0 text-xs text-n-violet-11">
      {{ block.summary(data, t) }}
    </p>
    <NodeOutputs :node-id="id" :outputs="outputs" />
  </div>
</template>
