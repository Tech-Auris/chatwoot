<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import FormField from './shared/FormField.vue';
import IdSelect from './shared/IdSelect.vue';
import { useNodeForm } from './shared/useNodeForm';

// Executar fluxo: another published flow runs for the same contact and conversation, and
// this one waits for it to end (Flows::Nodes::SubflowNode).
const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

// The panel passes node/flow to every form; this one does not need the node.
defineOptions({ inheritAttrs: false });

const { t } = useI18n();
const form = useNodeForm(
  () => props.modelValue,
  emit,
  () => ({
    name: '',
    flow_id: null,
  })
);

const flows = useMapGetter('flows/getFlows');
const options = computed(() =>
  flows.value
    .filter(
      item =>
        item.id !== props.flow?.id &&
        item.published_version &&
        !item.archived_at
    )
    .map(item => ({ id: item.id, name: item.name }))
);
</script>

<template>
  <div class="flex flex-col gap-5">
    <FormField
      :label="t('FLOW_BLOCKS.SUBFLOW.FLOW')"
      :hint="
        options.length
          ? t('FLOW_BLOCKS.SUBFLOW.FLOW_HINT')
          : t('FLOW_BLOCKS.SUBFLOW.NONE_PUBLISHED')
      "
    >
      <IdSelect
        v-model="form.flow_id"
        :options="options"
        :placeholder="t('FLOW_BLOCKS.SUBFLOW.PLACEHOLDER')"
      />
    </FormField>
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.SUBFLOW.HINT') }}
    </p>
  </div>
</template>
