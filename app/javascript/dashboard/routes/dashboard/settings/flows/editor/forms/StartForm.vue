<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useMapGetter } from 'dashboard/composables/store';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import RadioCard from 'dashboard/components-next/radioCard/RadioCard.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
import FormField from './shared/FormField.vue';
import IdMultiSelect from './shared/IdMultiSelect.vue';
import SegmentedChoice from './shared/SegmentedChoice.vue';
import WeekdayPicker from './shared/WeekdayPicker.vue';
import FlowEventTrigger from './shared/FlowEventTrigger.vue';
import { useNodeForm } from './shared/useNodeForm';
import { triggerDefaults } from './shared/defaults';
import { TRIGGER_TYPES, scheduleAudienceSize } from './shared/validators';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

// Edits `flow.trigger` (the Início block).
// The panel passes node/flow to every form; this one does not need the node.
defineOptions({ inheritAttrs: false });

const { t } = useI18n();
const store = useStore();
const inboxes = useMapGetter('inboxes/getInboxes');
const labels = useMapGetter('labels/getLabels');
const funnelStages = useMapGetter('funnelStages/getFunnelStages');
const pipelines = useMapGetter('pipelines/getPipelines');

const form = useNodeForm(() => props.modelValue, emit, triggerDefaults);

const isKeyword = computed(() => form.type === 'keyword');
// Only the patient's message starts these, so only they have inbox, audience and exclusions.
const isMessageTrigger = computed(() =>
  ['conversation_started', 'keyword'].includes(form.type)
);

// The server gives the URL to a flow saved with the webhook trigger; it answers once published.
const webhookUrl = computed(() =>
  props.flow?.trigger?.type === 'webhook' ? props.flow.webhook_url : ''
);

const WEBHOOK_BODY = JSON.stringify(
  {
    contact: { phone_number: '+5511999999999', name: 'Maria Silva' },
    data: { procedimento: 'Botox' },
  },
  null,
  2
);

// Agendado and Manual: one run per contact (talks to each) or one run for the whole list
// (integrations, Flows::RunMode), which loads its contacts with a Público block.
const runModeOptions = computed(() => [
  { value: 'per_contact', label: t('FLOW_BLOCKS.START.RUN_MODE_PER_CONTACT') },
  { value: 'once', label: t('FLOW_BLOCKS.START.RUN_MODE_ONCE') },
]);
const runMode = computed({
  get: () => form.run_mode || 'per_contact',
  set: value => {
    form.run_mode = value;
  },
});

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

const keywordsError = computed(() =>
  isKeyword.value && !(form.keywords || []).length
    ? t('FLOW_BLOCKS.START.KEYWORDS_REQUIRED')
    : ''
);

const pipelineStagesError = computed(() =>
  (form.pipeline_stage_ids || []).length
    ? ''
    : t('FLOW_BLOCKS.START.PIPELINE_STAGES_REQUIRED')
);

const scheduleDaysError = computed(() =>
  (form.schedule.days || []).length
    ? ''
    : t('FLOW_BLOCKS.SCHEDULE.NO_DAYS_ERROR')
);

const scheduleAudienceError = computed(() =>
  scheduleAudienceSize(form.schedule)
    ? ''
    : t('FLOW_BLOCKS.START.SCHEDULE_AUDIENCE_REQUIRED')
);

const copyWebhookUrl = async () => {
  await copyTextToClipboard(webhookUrl.value);
  useAlert(t('FLOW_BLOCKS.START.WEBHOOK_COPIED'));
};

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
    <FormField :label="t('FLOW_BLOCKS.START.TRIGGER')">
      <div class="grid gap-2 sm:grid-cols-2">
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

    <FlowEventTrigger v-if="form.type === 'event'" v-model="form.event" />

    <FormField
      v-else-if="form.type === 'pipeline_stage'"
      :label="t('FLOW_BLOCKS.START.PIPELINE_STAGES')"
      :hint="t('FLOW_BLOCKS.START.PIPELINE_STAGES_HINT')"
      :error="pipelineStagesError"
    >
      <IdMultiSelect
        v-model="form.pipeline_stage_ids"
        :options="pipelineStageOptions"
      />
    </FormField>

    <template v-else-if="form.type === 'scheduled'">
      <FormField
        :label="t('FLOW_BLOCKS.START.SCHEDULE_WHEN')"
        :hint="t('FLOW_BLOCKS.START.SCHEDULE_WHEN_HINT')"
        :error="scheduleDaysError"
      >
        <div class="flex flex-col gap-2">
          <WeekdayPicker v-model="form.schedule.days" />
          <Input
            v-model="form.schedule.time"
            type="time"
            size="sm"
            class="w-32"
          />
        </div>
      </FormField>
      <FormField
        v-if="runMode !== 'once'"
        :label="t('FLOW_BLOCKS.START.SCHEDULE_AUDIENCE')"
        :hint="t('FLOW_BLOCKS.START.SCHEDULE_AUDIENCE_HINT')"
        :error="scheduleAudienceError"
      >
        <div class="flex flex-col gap-3">
          <div class="flex flex-col gap-1">
            <span class="text-xs text-n-slate-11">
              {{ t('FLOW_BLOCKS.START.SCHEDULE_LABELS') }}
            </span>
            <IdMultiSelect
              v-model="form.schedule.label_ids"
              :options="labelOptions"
            />
          </div>
          <div class="flex flex-col gap-1">
            <span class="text-xs text-n-slate-11">
              {{ t('FLOW_BLOCKS.START.SCHEDULE_FUNNEL_STAGES') }}
            </span>
            <IdMultiSelect
              v-model="form.schedule.funnel_stage_ids"
              :options="funnelStageOptions"
            />
          </div>
          <div v-if="pipelineStageOptions.length" class="flex flex-col gap-1">
            <span class="text-xs text-n-slate-11">
              {{ t('FLOW_BLOCKS.START.SCHEDULE_PIPELINE_STAGES') }}
            </span>
            <IdMultiSelect
              v-model="form.schedule.pipeline_stage_ids"
              :options="pipelineStageOptions"
            />
          </div>
        </div>
      </FormField>
    </template>

    <template v-else-if="form.type === 'webhook'">
      <FormField :label="t('FLOW_BLOCKS.START.WEBHOOK_URL')">
        <div v-if="webhookUrl" class="flex items-center gap-2">
          <code
            class="flex-1 min-w-0 px-2 py-1.5 text-xs break-all rounded-md bg-n-alpha-1 text-n-slate-12"
            data-test="webhook-url"
          >
            {{ webhookUrl }}
          </code>
          <Button
            type="button"
            icon="i-lucide-copy"
            size="xs"
            variant="faded"
            color="slate"
            :label="t('FLOW_BLOCKS.START.WEBHOOK_COPY')"
            @click="copyWebhookUrl"
          />
        </div>
        <p v-else class="mb-0 text-xs text-n-slate-11">
          {{ t('FLOW_BLOCKS.START.WEBHOOK_URL_PENDING') }}
        </p>
        <p class="mb-0 text-xs text-n-slate-11">
          {{ t('FLOW_BLOCKS.START.WEBHOOK_URL_HINT') }}
        </p>
      </FormField>
      <FormField
        :label="t('FLOW_BLOCKS.START.WEBHOOK_BODY')"
        :hint="t('FLOW_BLOCKS.START.WEBHOOK_BODY_HINT')"
      >
        <div
          class="p-3 overflow-x-auto font-mono text-xs rounded-md bg-n-alpha-1 text-n-slate-12"
        >
          <span class="whitespace-pre">{{ WEBHOOK_BODY }}</span>
        </div>
      </FormField>
    </template>

    <p v-else-if="form.type === 'manual'" class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.START.MANUAL_HINT') }}
    </p>

    <FormField
      v-if="['scheduled', 'manual'].includes(form.type)"
      :label="t('FLOW_BLOCKS.START.RUN_MODE')"
      :hint="
        runMode === 'once'
          ? t('FLOW_BLOCKS.START.RUN_MODE_ONCE_HINT')
          : t('FLOW_BLOCKS.START.RUN_MODE_PER_CONTACT_HINT')
      "
    >
      <SegmentedChoice v-model="runMode" :options="runModeOptions" />
    </FormField>

    <template v-if="isMessageTrigger">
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

      <FormField
        :label="t('FLOW_BLOCKS.START.INBOXES')"
        :hint="
          form.inbox_scope === 'secretary'
            ? t('FLOW_BLOCKS.START.INBOX_SCOPE_SECRETARY_HINT')
            : t('FLOW_BLOCKS.START.INBOX_ANY_HINT')
        "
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
