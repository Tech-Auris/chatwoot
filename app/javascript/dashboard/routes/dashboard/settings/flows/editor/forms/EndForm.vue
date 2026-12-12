<script setup>
import { useI18n } from 'vue-i18n';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import TextWithVariables from './shared/TextWithVariables.vue';
import { useNodeForm } from './shared/useNodeForm';
import { endDefaults } from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();

const form = useNodeForm(() => props.modelValue, emit, endDefaults);
</script>

<template>
  <div class="flex flex-col gap-5">
    <TextWithVariables
      v-model="form.message"
      :label="t('FLOW_BLOCKS.END.MESSAGE')"
      :placeholder="t('FLOW_BLOCKS.END.MESSAGE_PLACEHOLDER')"
      :flow="flow"
      :node="node"
    />
    <label
      v-if="!form.error"
      class="flex items-center gap-2 text-sm text-n-slate-12"
    >
      <Checkbox v-model="form.resolve" />
      {{ t('FLOW_BLOCKS.END.RESOLVE') }}
    </label>
    <label class="flex items-center gap-2 text-sm text-n-slate-12">
      <Checkbox v-model="form.error" />
      {{ t('FLOW_BLOCKS.END.ERROR') }}
    </label>
    <TextWithVariables
      v-if="form.error"
      v-model="form.error_message"
      :label="t('FLOW_BLOCKS.END.ERROR_MESSAGE')"
      :placeholder="t('FLOW_BLOCKS.END.ERROR_MESSAGE_PLACEHOLDER')"
      :flow="flow"
      :node="node"
    />
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.END.HINT') }}
    </p>
  </div>
</template>
