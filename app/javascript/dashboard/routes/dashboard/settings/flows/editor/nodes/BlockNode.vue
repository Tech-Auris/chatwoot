<script setup>
import { computed, inject } from 'vue';
import { useI18n } from 'vue-i18n';
import { Handle, Position } from '@vue-flow/core';
import { getBlockType, outputsFor } from '../blockTypes';
import { FLOW_EDITOR_CONTEXT } from '../context';
import { runsOnce } from '../forms/shared/validators';
import { triggerEntry } from '../triggerCatalog';
import NodeOutputs from './NodeOutputs.vue';

const props = defineProps({
  id: { type: String, required: true },
  type: { type: String, required: true },
  data: { type: Object, default: () => ({}) },
  selected: { type: Boolean, default: false },
});

// Vue Flow passes many internal props; they must not land on the DOM.
defineOptions({ inheritAttrs: false });

const { t } = useI18n();
const { issuesByNode, referenceContext, runNow } = inject(FLOW_EDITOR_CONTEXT);

const block = computed(() => getBlockType(props.type));
const outputs = computed(() =>
  outputsFor({ type: props.type, data: props.data })
);
const summary = computed(
  () => block.value.summary(props.data, t, referenceContext.value) || ''
);
const issues = computed(() => issuesByNode.value[props.id]);

// "Executar agora" (like n8n's "Execute workflow"): only in the editor, which provides runNow.
const showRunNow = computed(
  () =>
    Boolean(runNow) &&
    props.type === 'start' &&
    runsOnce(referenceContext.value?.flow?.trigger)
);

// The Início shows its gatilho like an n8n trigger: "Atendimento" over "Conversa criada".
const trigger = computed(() =>
  props.type === 'start'
    ? triggerEntry(referenceContext.value?.flow?.trigger)
    : null
);
const header = computed(() => {
  if (!trigger.value) {
    return {
      icon: block.value.icon,
      label: t(block.value.labelKey),
      title: props.data.name,
    };
  }
  const { group, item } = trigger.value;
  return {
    icon: group.icon,
    label: t(`FLOW_EDITOR.TRIGGERS.GROUPS.${group.key.toUpperCase()}`),
    title: t(`FLOW_EDITOR.TRIGGERS.ITEMS.${item.key.toUpperCase()}`),
  };
});

const cardClass = computed(() => {
  if (props.selected) return 'border-n-brand ring-2 ring-n-brand/30';
  if (issues.value?.errors) return 'border-n-ruby-9';
  return 'border-n-weak';
});
</script>

<template>
  <div
    class="relative border border-t-4 shadow-sm w-64 rounded-xl bg-n-solid-1"
    :class="[block.color.accent, cardClass, { 'rounded-l-[2rem]': trigger }]"
  >
    <span
      v-if="type === 'start'"
      class="absolute -translate-y-1/2 i-lucide-zap size-4 text-n-amber-9 top-1/2 right-full me-2"
      aria-hidden="true"
    />
    <button
      v-if="showRunNow"
      type="button"
      class="absolute left-0 flex items-center gap-1.5 !px-3 !py-1.5 mb-3 text-xs font-medium text-white shadow-sm !rounded-lg bottom-full bg-n-brand whitespace-nowrap nodrag"
      @click.stop="runNow"
    >
      <span class="i-lucide-play size-3.5" />
      {{ t('FLOW_EDITOR.RUN_NOW') }}
    </button>
    <Handle
      v-if="block.hasTarget"
      type="target"
      :position="Position.Left"
      class="!size-3 !border-2 !border-n-solid-1 !bg-n-slate-9"
    />
    <div class="flex items-start gap-2 px-3 pt-3">
      <span
        class="flex items-center justify-center rounded-lg size-7 shrink-0"
        :class="block.color.iconBg"
      >
        <span class="size-4" :class="[header.icon, block.color.icon]" />
      </span>
      <div class="flex-1 min-w-0">
        <p class="mb-0 text-xs text-n-slate-11">{{ header.label }}</p>
        <p
          v-if="header.title"
          class="mb-0 text-sm font-medium truncate text-n-slate-12"
        >
          {{ header.title }}
        </p>
      </div>
      <span
        v-if="issues"
        class="size-4 shrink-0 i-lucide-triangle-alert"
        :class="issues.errors ? 'text-n-ruby-9' : 'text-n-amber-9'"
      />
    </div>
    <p class="px-3 pt-1 pb-3 mb-0 text-xs truncate text-n-slate-11">
      {{ summary || t('FLOW_EDITOR.SUMMARY.EMPTY') }}
    </p>
    <NodeOutputs :node-id="id" :outputs="outputs" />
  </div>
</template>
