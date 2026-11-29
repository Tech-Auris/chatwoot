<script setup>
import { computed, onMounted, toRaw } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useMapGetter } from 'dashboard/composables/store';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import AutomationActionFunnelStageInput from 'dashboard/components/widgets/AutomationActionFunnelStageInput.vue';
import FormField from './shared/FormField.vue';
import IdMultiSelect from './shared/IdMultiSelect.vue';
import IdSelect from './shared/IdSelect.vue';
import TextWithVariables from './shared/TextWithVariables.vue';
import VariableInserter from './shared/VariableInserter.vue';
import AttributeTargetPicker from './shared/AttributeTargetPicker.vue';
import { shortId, useNodeForm } from './shared/useNodeForm';
import { crmActionDefaults } from './shared/defaults';
import { appendToken } from './shared/textHelpers';
import { PRIORITY_CONDITION_VALUES } from 'dashboard/constants/automation';
import { ORIGEM_OPTIONS } from 'dashboard/helper/origemOptions';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
  node: { type: Object, default: null },
  flow: { type: Object, default: null },
});

const emit = defineEmits(['update:modelValue']);

const { t } = useI18n();
const store = useStore();
const labels = useMapGetter('labels/getLabels');
const funnelStages = useMapGetter('funnelStages/getFunnelStages');
const pipelines = useMapGetter('pipelines/getPipelines');
const conversionEvents = useMapGetter('conversionEvents/getConversionEvents');

const form = useNodeForm(() => props.modelValue, emit, crmActionDefaults);

// `move_to_pipeline_stage` shows as the same "Mover no funil" and is picked
// through the funnel, as in Automations.
const ACTION_NAMES = [
  'add_label',
  'remove_label',
  'set_custom_attribute',
  'remove_custom_attribute',
  'move_to_funnel_stage',
  'change_priority',
  'assign_origem',
  'add_private_note',
  'trigger_conversion_event',
];

const actionOptions = computed(() =>
  ACTION_NAMES.map(name => ({
    value: name,
    label: t(`FLOW_BLOCKS.CRM_ACTION.ACTIONS.${name.toUpperCase()}`),
  }))
);

const displayName = action =>
  action.action_name === 'move_to_pipeline_stage'
    ? 'move_to_funnel_stage'
    : action.action_name;

const defaultParams = name => {
  if (name === 'set_custom_attribute')
    return [{ target: 'contact', key: '', value: '' }];
  if (name === 'remove_custom_attribute')
    return [{ target: 'contact', key: '' }];
  return [];
};

const addAction = () =>
  form.actions.push({
    action_name: 'add_label',
    action_params: [],
  });

const setActionName = (action, name) => {
  action.action_name = name;
  action.action_params = defaultParams(name);
};

const removeAction = index => form.actions.splice(index, 1);

const moveAction = (index, offset) => {
  const target = index + offset;
  if (target < 0 || target >= form.actions.length) return;
  const [action] = form.actions.splice(index, 1);
  form.actions.splice(target, 0, action);
};

const labelOptions = computed(() =>
  (labels.value || []).map(label => ({ id: label.title, name: label.title }))
);

const priorityOptions = computed(() =>
  PRIORITY_CONDITION_VALUES.map(item => ({
    value: item.id,
    label: t(`AUTOMATION.PRIORITY_TYPES.${item.i18nKey}`),
  }))
);

const origemOptions = ORIGEM_OPTIONS.map(name => ({ id: name, name }));

// Only the events meant for automation actions, as in Automations.
const conversionEventOptions = computed(() =>
  (conversionEvents.value || [])
    .filter(
      event => event.trigger_type === 'automation_action' && event.enabled
    )
    .map(event => ({ id: event.id, name: event.name }))
);

const agendamentoStages = computed(() =>
  (funnelStages.value || []).map(stage => ({
    id: stage.id,
    name: stage.name,
    requires_loss_reason: stage.requires_loss_reason,
  }))
);

const stageRequiresLossReason = action => {
  const [stageId] = action.action_params || [];
  if (!stageId) return false;
  if (action.action_name === 'move_to_pipeline_stage')
    return (pipelines.value || []).some(pipeline =>
      (pipeline.stages || []).some(
        stage => stage.id === stageId && stage.kind === 'lost'
      )
    );
  return agendamentoStages.value.some(
    stage => stage.id === stageId && stage.requires_loss_reason
  );
};

// The funnel input works with `{ id }` objects; the block keeps the ids.
const stageParams = action =>
  (action.action_params || []).filter(Boolean).map(id => ({ id }));

const setStageParams = (action, params) => {
  action.action_params = (params || [])
    .filter(param => param?.id)
    .map(param => param.id);
};

const onFunnelChange = (action, { actionName, params }) => {
  action.action_name = actionName;
  setStageParams(action, params);
};

const lossReasonMissing = action =>
  stageRequiresLossReason(action) && !action.action_params?.[1];

const attributeParam = action => action.action_params?.[0] || {};

const attributeTarget = action => {
  const { target, key } = attributeParam(action);
  return key ? { type: `${target}_attribute`, key } : null;
};

const setAttributeTarget = (action, value) => {
  action.action_params = [
    {
      ...attributeParam(action),
      target:
        value?.type === 'conversation_attribute' ? 'conversation' : 'contact',
      key: value?.key || '',
    },
  ];
};

const setAttributeValue = (action, value) => {
  action.action_params = [{ ...attributeParam(action), value }];
};

const insertInAttributeValue = (action, token) =>
  setAttributeValue(action, appendToken(attributeParam(action).value, token));

const singleParam = action => action.action_params?.[0] ?? null;
const setSingleParam = (action, value) => {
  action.action_params = value === null || value === '' ? [] : [value];
};

const noteText = action => action.action_params?.[0] || '';

// Actions have no id in the contract; rows keep a key per action object so a
// reorder moves the row's inputs along with it.
const rowKeys = new WeakMap();
const rowKey = action => {
  const raw = toRaw(action);
  if (!rowKeys.has(raw)) rowKeys.set(raw, shortId());
  return rowKeys.get(raw);
};

onMounted(() => {
  store.dispatch('funnelStages/get');
  store.dispatch('pipelines/get');
  store.dispatch('lossReasons/get');
  store.dispatch('conversionEvents/get');
});
</script>

<template>
  <div class="flex flex-col gap-4">
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.CRM_ACTION.INTRO') }}
    </p>

    <div
      v-for="(action, index) in form.actions"
      :key="rowKey(action)"
      class="flex flex-col gap-3 p-3 rounded-lg outline outline-1 outline-n-weak"
      data-test="crm-action"
    >
      <div class="flex items-center gap-2">
        <span class="text-xs tabular-nums text-n-slate-11">{{
          index + 1
        }}</span>
        <Select
          :model-value="displayName(action)"
          :options="actionOptions"
          class="flex-1 min-w-0 [&>select]:w-full"
          @update:model-value="name => setActionName(action, name)"
        />
        <Button
          type="button"
          icon="i-lucide-arrow-up"
          size="xs"
          variant="ghost"
          color="slate"
          :disabled="index === 0"
          @click="moveAction(index, -1)"
        />
        <Button
          type="button"
          icon="i-lucide-arrow-down"
          size="xs"
          variant="ghost"
          color="slate"
          :disabled="index === form.actions.length - 1"
          @click="moveAction(index, 1)"
        />
        <Button
          type="button"
          icon="i-lucide-trash-2"
          size="xs"
          variant="ghost"
          color="slate"
          @click="removeAction(index)"
        />
      </div>

      <IdMultiSelect
        v-if="['add_label', 'remove_label'].includes(action.action_name)"
        v-model="action.action_params"
        :options="labelOptions"
      />

      <template v-else-if="action.action_name === 'set_custom_attribute'">
        <AttributeTargetPicker
          :model-value="attributeTarget(action)"
          @update:model-value="value => setAttributeTarget(action, value)"
        />
        <div class="flex items-center gap-2">
          <Input
            :model-value="attributeParam(action).value || ''"
            size="sm"
            class="flex-1"
            :placeholder="t('FLOW_BLOCKS.CRM_ACTION.VALUE_PLACEHOLDER')"
            @update:model-value="value => setAttributeValue(action, value)"
          />
          <VariableInserter
            :flow="flow"
            :node="node"
            @insert="token => insertInAttributeValue(action, token)"
          />
        </div>
      </template>

      <AttributeTargetPicker
        v-else-if="action.action_name === 'remove_custom_attribute'"
        :model-value="attributeTarget(action)"
        @update:model-value="value => setAttributeTarget(action, value)"
      />

      <template
        v-else-if="
          ['move_to_funnel_stage', 'move_to_pipeline_stage'].includes(
            action.action_name
          )
        "
      >
        <div class="flex flex-wrap items-center gap-2">
          <AutomationActionFunnelStageInput
            :model-value="stageParams(action)"
            :action-name="action.action_name"
            :stages="agendamentoStages"
            @update:model-value="params => setStageParams(action, params)"
            @change="change => onFunnelChange(action, change)"
          />
        </div>
        <p v-if="lossReasonMissing(action)" class="mb-0 text-xs text-n-ruby-11">
          {{ t('FLOW_BLOCKS.CRM_ACTION.LOSS_REASON_REQUIRED') }}
        </p>
      </template>

      <Select
        v-else-if="action.action_name === 'change_priority'"
        :model-value="singleParam(action) || ''"
        :options="priorityOptions"
        :placeholder="t('FLOW_BLOCKS.CRM_ACTION.PRIORITY_PLACEHOLDER')"
        @update:model-value="value => setSingleParam(action, value)"
      />

      <IdSelect
        v-else-if="action.action_name === 'assign_origem'"
        :model-value="singleParam(action)"
        :options="origemOptions"
        :placeholder="t('FLOW_BLOCKS.CRM_ACTION.ORIGEM_PLACEHOLDER')"
        @update:model-value="value => setSingleParam(action, value)"
      />

      <TextWithVariables
        v-else-if="action.action_name === 'add_private_note'"
        :model-value="noteText(action)"
        :placeholder="t('FLOW_BLOCKS.CRM_ACTION.NOTE_PLACEHOLDER')"
        :flow="flow"
        :node="node"
        @update:model-value="value => setSingleParam(action, value)"
      />

      <FormField
        v-else-if="action.action_name === 'trigger_conversion_event'"
        :hint="
          conversionEventOptions.length
            ? ''
            : t('FLOW_BLOCKS.CRM_ACTION.NO_CONVERSION_EVENTS')
        "
      >
        <IdSelect
          :model-value="singleParam(action)"
          :options="conversionEventOptions"
          :placeholder="
            t('FLOW_BLOCKS.CRM_ACTION.CONVERSION_EVENT_PLACEHOLDER')
          "
          @update:model-value="value => setSingleParam(action, value)"
        />
      </FormField>
    </div>

    <p v-if="!form.actions.length" class="mb-0 text-sm text-n-slate-11">
      {{ t('FLOW_BLOCKS.CRM_ACTION.EMPTY') }}
    </p>

    <Button
      type="button"
      icon="i-lucide-plus"
      size="sm"
      variant="faded"
      color="slate"
      class="w-fit"
      :label="t('FLOW_BLOCKS.CRM_ACTION.ADD_ACTION')"
      @click="addAction"
    />
  </div>
</template>
