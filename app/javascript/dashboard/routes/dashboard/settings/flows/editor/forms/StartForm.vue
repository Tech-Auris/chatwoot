<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useMapGetter } from 'dashboard/composables/store';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import RadioCard from 'dashboard/components-next/radioCard/RadioCard.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
import FormField from './shared/FormField.vue';
import IdMultiSelect from './shared/IdMultiSelect.vue';
import SegmentedChoice from './shared/SegmentedChoice.vue';
import { useNodeForm } from './shared/useNodeForm';
import { triggerDefaults } from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

// Edits `flow.trigger` (the Início block).
// The panel passes node/flow to every form; this one does not need them.
defineOptions({ inheritAttrs: false });

const { t } = useI18n();
const store = useStore();
const inboxes = useMapGetter('inboxes/getInboxes');
const labels = useMapGetter('labels/getLabels');
const funnelStages = useMapGetter('funnelStages/getFunnelStages');
const pipelines = useMapGetter('pipelines/getPipelines');

const form = useNodeForm(() => props.modelValue, emit, triggerDefaults);

const isManual = computed(() => form.type === 'manual');
const isKeyword = computed(() => form.type === 'keyword');
const isSystemFlow = computed(() => !!props.flow?.system_key);

const TRIGGER_TYPES = ['conversation_started', 'keyword', 'manual'];

const scopeOptions = computed(() => [
  { value: 'secretary', label: t('FLOW_BLOCKS.START.INBOX_SCOPE_SECRETARY') },
  { value: 'selected', label: t('FLOW_BLOCKS.START.INBOX_SCOPE_SELECTED') },
]);

const keywordMatchOptions = computed(() => [
  { value: 'equals', label: t('FLOW_BLOCKS.START.KEYWORD_MATCH_EQUALS') },
  { value: 'contains', label: t('FLOW_BLOCKS.START.KEYWORD_MATCH_CONTAINS') },
]);

const keywordScopeOptions = computed(() => [
  {
    value: 'first_message',
    label: t('FLOW_BLOCKS.START.KEYWORD_SCOPE_FIRST'),
  },
  { value: 'any', label: t('FLOW_BLOCKS.START.KEYWORD_SCOPE_ANY') },
]);

const audienceOptions = computed(() =>
  ['all', 'new', 'returning'].map(value => ({
    value,
    label: t(`FLOW_BLOCKS.START.AUDIENCE_${value.toUpperCase()}`),
  }))
);

const inboxOptions = computed(() =>
  (inboxes.value || []).map(inbox => ({ id: inbox.id, name: inbox.name }))
);
const labelOptions = computed(() =>
  (labels.value || []).map(label => ({ id: label.id, name: label.title }))
);
const funnelStageOptions = computed(() =>
  (funnelStages.value || []).map(stage => ({ id: stage.id, name: stage.name }))
);
const pipelineStageOptions = computed(() =>
  (pipelines.value || []).flatMap(pipeline =>
    (pipeline.stages || []).map(stage => ({
      id: stage.id,
      name: `${pipeline.name} · ${stage.name}`,
    }))
  )
);

const inboxError = computed(() =>
  !isManual.value &&
  form.inbox_scope === 'selected' &&
  !(form.inbox_ids || []).length
    ? t('FLOW_BLOCKS.START.INBOX_REQUIRED')
    : ''
);

const keywordsError = computed(() =>
  isKeyword.value && !(form.keywords || []).length
    ? t('FLOW_BLOCKS.START.KEYWORDS_REQUIRED')
    : ''
);

// "Uma vez por contato a cada N horas/dias", saved as minutes.
const DAY = 24 * 60;
const cooldownUnitFor = minutes => {
  if (!minutes) return 'none';
  return minutes % DAY === 0 ? 'days' : 'hours';
};
const cooldownUnit = ref(cooldownUnitFor(form.cooldown_minutes));
watch(
  () => form.cooldown_minutes,
  minutes => {
    if (!minutes) cooldownUnit.value = 'none';
    else if (cooldownUnit.value === 'none')
      cooldownUnit.value = cooldownUnitFor(minutes);
  }
);

const cooldownUnitOptions = computed(() => [
  { value: 'none', label: t('FLOW_BLOCKS.START.COOLDOWN_NONE') },
  { value: 'hours', label: t('FLOW_BLOCKS.COMMON.UNITS.HOURS') },
  { value: 'days', label: t('FLOW_BLOCKS.COMMON.UNITS.DAYS') },
]);

const unitMinutes = unit => (unit === 'days' ? DAY : 60);

const cooldownAmount = computed(() => {
  if (!form.cooldown_minutes || cooldownUnit.value === 'none') return '';
  return Math.round(form.cooldown_minutes / unitMinutes(cooldownUnit.value));
});

const setCooldownUnit = unit => {
  const amount = cooldownAmount.value || 1;
  cooldownUnit.value = unit;
  form.cooldown_minutes = unit === 'none' ? null : amount * unitMinutes(unit);
};

const setCooldownAmount = value => {
  // Clearing the field keeps the last valid amount; "Sem limite" turns it off.
  const amount = Number(value);
  if (amount > 0)
    form.cooldown_minutes = amount * unitMinutes(cooldownUnit.value);
};

onMounted(() => {
  store.dispatch('funnelStages/get');
  store.dispatch('pipelines/get');
});
</script>

<template>
  <div class="flex flex-col gap-5">
    <div
      v-if="isSystemFlow"
      class="p-3 text-xs rounded-lg bg-n-amber-2 text-n-amber-11"
    >
      {{ t('FLOW_BLOCKS.START.SYSTEM_FLOW_NOTE') }}
    </div>

    <FormField :label="t('FLOW_BLOCKS.START.TRIGGER')">
      <div class="flex flex-col gap-2">
        <RadioCard
          v-for="type in TRIGGER_TYPES"
          :id="`flow-trigger-${type}`"
          :key="type"
          :label="t(`FLOW_BLOCKS.START.TRIGGERS.${type.toUpperCase()}`)"
          :description="
            t(`FLOW_BLOCKS.START.TRIGGERS.${type.toUpperCase()}_DESCRIPTION`)
          "
          :is-active="form.type === type"
          @select="form.type = type"
        />
      </div>
    </FormField>

    <template v-if="isKeyword">
      <FormField
        :label="t('FLOW_BLOCKS.START.KEYWORDS')"
        :hint="t('FLOW_BLOCKS.START.KEYWORDS_HINT')"
        :error="keywordsError"
      >
        <TagInput
          v-model="form.keywords"
          :placeholder="t('FLOW_BLOCKS.START.KEYWORDS_PLACEHOLDER')"
          :auto-open-dropdown="false"
        />
      </FormField>
      <div class="flex flex-wrap gap-2">
        <Select v-model="form.keyword_match" :options="keywordMatchOptions" />
        <Select v-model="form.keyword_scope" :options="keywordScopeOptions" />
      </div>
    </template>

    <p v-if="isManual" class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.START.MANUAL_HINT') }}
    </p>

    <template v-else>
      <FormField
        :label="t('FLOW_BLOCKS.START.INBOXES')"
        :hint="
          form.inbox_scope === 'secretary'
            ? t('FLOW_BLOCKS.START.INBOX_SCOPE_SECRETARY_HINT')
            : ''
        "
        :error="inboxError"
      >
        <SegmentedChoice v-model="form.inbox_scope" :options="scopeOptions" />
        <IdMultiSelect
          v-if="form.inbox_scope === 'selected'"
          v-model="form.inbox_ids"
          :options="inboxOptions"
        />
      </FormField>

      <FormField :label="t('FLOW_BLOCKS.START.AUDIENCE')">
        <Select
          v-model="form.audience"
          :options="audienceOptions"
          class="!w-full [&>select]:w-full"
        />
      </FormField>

      <FormField
        :label="t('FLOW_BLOCKS.START.EXCLUDE')"
        :hint="t('FLOW_BLOCKS.START.EXCLUDE_HINT')"
      >
        <div class="flex flex-col gap-3">
          <div class="flex flex-col gap-1">
            <span class="text-xs text-n-slate-11">
              {{ t('FLOW_BLOCKS.START.EXCLUDE_LABELS') }}
            </span>
            <IdMultiSelect
              v-model="form.exclude.label_ids"
              :options="labelOptions"
            />
          </div>
          <div class="flex flex-col gap-1">
            <span class="text-xs text-n-slate-11">
              {{ t('FLOW_BLOCKS.START.EXCLUDE_FUNNEL_STAGES') }}
            </span>
            <IdMultiSelect
              v-model="form.exclude.funnel_stage_ids"
              :options="funnelStageOptions"
            />
          </div>
          <div v-if="pipelineStageOptions.length" class="flex flex-col gap-1">
            <span class="text-xs text-n-slate-11">
              {{ t('FLOW_BLOCKS.START.EXCLUDE_PIPELINE_STAGES') }}
            </span>
            <IdMultiSelect
              v-model="form.exclude.pipeline_stage_ids"
              :options="pipelineStageOptions"
            />
          </div>
          <label class="flex items-center gap-2 text-sm text-n-slate-12">
            <Checkbox v-model="form.exclude.human_assigned" />
            {{ t('FLOW_BLOCKS.START.EXCLUDE_HUMAN_ASSIGNED') }}
          </label>
        </div>
      </FormField>

      <FormField
        :label="t('FLOW_BLOCKS.START.COOLDOWN')"
        :hint="t('FLOW_BLOCKS.START.COOLDOWN_HINT')"
      >
        <div class="flex items-center gap-2">
          <Input
            v-if="cooldownUnit !== 'none'"
            :model-value="cooldownAmount"
            type="number"
            size="sm"
            class="w-24"
            @update:model-value="setCooldownAmount"
          />
          <Select
            :model-value="cooldownUnit"
            :options="cooldownUnitOptions"
            @update:model-value="setCooldownUnit"
          />
        </div>
      </FormField>
    </template>
  </div>
</template>
