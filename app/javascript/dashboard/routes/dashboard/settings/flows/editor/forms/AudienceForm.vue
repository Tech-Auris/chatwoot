<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import AudiencesAPI from 'dashboard/api/audiences';
import FormField from './shared/FormField.vue';
import IdMultiSelect from './shared/IdMultiSelect.vue';
import { useNodeForm } from './shared/useNodeForm';

// The "Público" block of a run without contact ("Uma execução só", Flows::AudienceList): the
// chosen Públicos, narrowed by labels, sorted and limited, for the Webhook to send in batches.
const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
});

// The panel also passes `node` and `flow`, which this form does not need.
defineOptions({ inheritAttrs: false });

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const form = useNodeForm(
  () => props.modelValue,
  emit,
  () => ({
    name: '',
    audience_ids: [],
    dedupe: true,
  })
);

const audiences = ref([]);
onMounted(async () => {
  const { data } = await AudiencesAPI.list();
  audiences.value = data.payload || data;
});

const options = computed(() =>
  audiences.value.map(audience => ({
    id: audience.id,
    name: `${audience.name} · ${audience.contacts_count}`,
  }))
);

const total = computed(() =>
  audiences.value
    .filter(audience => (form.audience_ids || []).includes(audience.id))
    .reduce((sum, audience) => sum + (audience.contacts_count || 0), 0)
);
</script>

<template>
  <div class="flex flex-col gap-5">
    <FormField
      :label="t('FLOW_BLOCKS.AUDIENCE.AUDIENCES')"
      :hint="t('FLOW_BLOCKS.AUDIENCE.AUDIENCES_HINT')"
    >
      <IdMultiSelect v-model="form.audience_ids" :options="options" />
    </FormField>
    <label class="flex items-center gap-2 text-sm text-n-slate-12">
      <Checkbox v-model="form.dedupe" />
      {{ t('FLOW_BLOCKS.AUDIENCE.DEDUPE') }}
    </label>
    <div
      class="flex flex-col gap-1 p-3 text-sm rounded-lg bg-n-alpha-1 text-n-slate-12"
    >
      <span class="font-medium">
        {{ t('FLOW_BLOCKS.AUDIENCE.TOTAL', { count: total }) }}
      </span>
      <span class="text-xs text-n-slate-11">
        {{ t('FLOW_BLOCKS.AUDIENCE.TOTAL_HINT') }}
      </span>
    </div>
    <FormField :label="t('FLOW_BLOCKS.AUDIENCE.FIELDS')">
      <code
        class="px-2 py-1.5 text-xs whitespace-pre-wrap rounded-md bg-n-alpha-1 text-n-slate-12"
      >
        {{ t('FLOW_BLOCKS.AUDIENCE.FIELDS_LIST') }}
      </code>
    </FormField>
  </div>
</template>
