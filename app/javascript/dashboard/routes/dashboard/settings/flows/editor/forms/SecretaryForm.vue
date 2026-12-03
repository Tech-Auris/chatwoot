<script setup>
import { useI18n } from 'vue-i18n';
import TextWithVariables from './shared/TextWithVariables.vue';
import { useNodeForm } from './shared/useNodeForm';
import { secretaryDefaults } from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();

const form = useNodeForm(() => props.modelValue, emit, secretaryDefaults);
</script>

<template>
  <div class="flex flex-col gap-5">
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.SECRETARY.INTRO') }}
    </p>
    <TextWithVariables
      v-model="form.message"
      :label="t('FLOW_BLOCKS.SECRETARY.MESSAGE')"
      :hint="t('FLOW_BLOCKS.SECRETARY.MESSAGE_HINT')"
      :placeholder="t('FLOW_BLOCKS.SECRETARY.MESSAGE_PLACEHOLDER')"
      :flow="flow"
      :node="node"
    />
    <TextWithVariables
      v-model="form.note"
      :label="t('FLOW_BLOCKS.SECRETARY.NOTE')"
      :hint="t('FLOW_BLOCKS.SECRETARY.NOTE_HINT')"
      :placeholder="t('FLOW_BLOCKS.SECRETARY.NOTE_PLACEHOLDER')"
      :flow="flow"
      :node="node"
    />
    <div class="p-3 rounded-lg bg-n-alpha-1">
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('FLOW_BLOCKS.SECRETARY.OUTPUT_HINT') }}
      </p>
    </div>
  </div>
</template>
