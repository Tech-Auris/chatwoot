<script setup>
import { ref, computed, h, shallowRef, useTemplateRef, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import { useMapGetter } from 'dashboard/composables/store';
import { useOperators } from 'dashboard/components-next/filter/operators';
import NextInput from 'dashboard/components-next/input/Input.vue';
import {
  getAttributes,
  offersLossReasonCondition,
} from 'dashboard/helper/automationHelper';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { DURATION_UNITS } from 'dashboard/components-next/input/constants';
import {
  AUTOMATION_RULE_EVENTS,
  DEFAULT_DELAY_MINUTES,
  APPOINTMENT_UPCOMING_EVENT,
  DEFAULT_APPOINTMENT_LEAD_HOURS,
  FLOW_ACTIVE_CONDITION,
  FLOW_BUILDER_EVENTS,
  MAX_APPOINTMENT_LEAD_HOURS,
  MIN_APPOINTMENT_LEAD_HOURS,
} from '../constants';
import AutomationRunTypeSelector from './AutomationRunTypeSelector.vue';
import AutomationWaitCondition from './AutomationWaitCondition.vue';
import AutomationInstantTrigger from './AutomationInstantTrigger.vue';

// "When it runs" of an automation rule: the run type (instant or after a wait), the event, its
// conditions and the wait. Edits `event_name`, `conditions`, `execution_delay` and
// `execution_delay_trigger` of the rule in place, so the Automations form and the flow builder's
// "Evento" trigger share one editor.
const props = defineProps({
  automationTypes: {
    type: Object,
    required: true,
  },
  getConditionDropdownValues: {
    type: Function,
    required: true,
  },
  appendNewCondition: {
    type: Function,
    required: true,
  },
  removeFilter: {
    type: Function,
    required: true,
  },
  onEventChange: {
    type: Function,
    required: true,
  },
  // A rule opened for editing: its wait is a saved one, hydrated from its conditions.
  isEditMode: {
    type: Boolean,
    default: false,
  },
  showResetMessage: {
    type: Boolean,
    default: false,
  },
  errors: {
    type: Object,
    default: () => ({}),
  },
  // The flow builder's gatilhos pick the event (and the wait) as a block, so its screen shows
  // only that event's settings: 'instant' or 'delayed', and the wait it is.
  lockedRunType: {
    type: String,
    default: null,
  },
  lockedWaitTrigger: {
    type: String,
    default: null,
  },
});

const automation = defineModel('automation', { type: Object, required: true });

const INPUT_TYPE_MAP = {
  multi_select: 'multiSelect',
  search_select: 'searchSelect',
  plain_text: 'plainText',
  comma_separated_plain_text: 'plainText',
  date: 'date',
  funnel_stage: 'funnelStage',
};

const { t } = useI18n();
const { isCloudFeatureEnabled } = useAccount();
const { operators } = useOperators();

const instantTriggerRef = useTemplateRef('instantTriggerRef');
const waitConditionRef = useTemplateRef('waitConditionRef');

const allowsDelayedExecution = computed(() =>
  isCloudFeatureEnabled(FEATURE_FLAGS.DELAYED_AUTOMATIONS)
);

// The wait lives here rather than in the wait section so that switching between the two run
// types doesn't discard a duration the user already typed in.
const isDelayed = ref(false);
const isSavedWait = ref(false);
const delayMinutes = ref(DEFAULT_DELAY_MINUTES);
const delayUnit = ref(DURATION_UNITS.HOURS);
const instantTriggerDraft = shallowRef(null);
const waitTriggerDraft = shallowRef(null);
const isSyncingDelayState = ref(false);
// Bumped on every open() so the wait section remounts and re-reads the rule it is given.
const waitSectionKey = ref(0);

const isFlowBuilderEnabled = computed(() =>
  isCloudFeatureEnabled(FEATURE_FLAGS.FLOW_BUILDER)
);

// "Consulta em N horas": hours before the appointment, saved as `execution_delay` in minutes.
const appointmentHours = ref(DEFAULT_APPOINTMENT_LEAD_HOURS);
const isAppointmentEvent = computed(
  () => automation.value?.event_name === APPOINTMENT_UPCOMING_EVENT
);
const appointmentHoursInvalid = computed(() => {
  const hours = Number(appointmentHours.value);
  return (
    !Number.isInteger(hours) ||
    hours < MIN_APPOINTMENT_LEAD_HOURS ||
    hours > MAX_APPOINTMENT_LEAD_HOURS
  );
});
const isAppointmentRule = computed(
  () => !isDelayed.value && isAppointmentEvent.value
);

const executionDelayInvalid = computed(
  () => isDelayed.value && !Number.isFinite(delayMinutes.value)
);

const statusOptions = computed(() =>
  (props.getConditionDropdownValues('status') || [])
    .filter(option => option.id !== 'all')
    .map(option => ({ value: option.id, label: option.name }))
);

const inboxOptions = computed(
  () => props.getConditionDropdownValues('inbox_id') || []
);

const cloneConditions = conditions => JSON.parse(JSON.stringify(conditions));

const captureTriggerDraft = () => {
  if (!automation.value) return null;

  return {
    eventName: automation.value.event_name,
    delayTrigger: automation.value.execution_delay_trigger,
    conditions: cloneConditions(automation.value.conditions),
  };
};

const restoreTriggerDraft = draft => {
  if (!automation.value || !draft) return;

  automation.value.event_name = draft.eventName;
  automation.value.execution_delay_trigger = draft.delayTrigger;
  automation.value.conditions = cloneConditions(draft.conditions);
};

// Show the wait in the largest whole unit (240 min → 4 hours). The delay is passed in by open()
// rather than read from `automation`, whose model prop only settles a tick later.
const syncDelayState = executionDelay => {
  isSyncingDelayState.value = true;
  isDelayed.value = props.lockedRunType
    ? props.lockedRunType === 'delayed'
    : Boolean(executionDelay);
  isSyncingDelayState.value = false;
  isSavedWait.value = props.isEditMode && Boolean(executionDelay);
  const minutes = executionDelay || DEFAULT_DELAY_MINUTES;
  if (minutes % 1440 === 0) delayUnit.value = DURATION_UNITS.DAYS;
  else if (minutes % 60 === 0) delayUnit.value = DURATION_UNITS.HOURS;
  else delayUnit.value = DURATION_UNITS.MINUTES;
  delayMinutes.value = minutes;
  waitSectionKey.value += 1;

  // Drafts are captured when the run type actually changes, so they start empty: seeding them
  // here would read `automation` before its model prop settles and keep the previous rule.
  instantTriggerDraft.value = null;
  waitTriggerDraft.value = null;
};

watch(
  isDelayed,
  (nextIsDelayed, previousIsDelayed) => {
    if (isSyncingDelayState.value) return;

    const currentDraft = captureTriggerDraft();
    if (previousIsDelayed) waitTriggerDraft.value = currentDraft;
    else instantTriggerDraft.value = currentDraft;

    const nextDraft = nextIsDelayed
      ? waitTriggerDraft.value
      : instantTriggerDraft.value;
    restoreTriggerDraft(nextDraft);
    // A restored in-form wait draft must hydrate like a saved wait instead of being reset on mount.
    isSavedWait.value = nextIsDelayed && Boolean(nextDraft);
  },
  { flush: 'sync' }
);

// `execution_delay` as the rule stores it: the wait, the appointment lead time, or none.
const resolvedDelay = () => {
  if (isDelayed.value) return delayMinutes.value;
  if (isAppointmentEvent.value) return Number(appointmentHours.value) * 60;
  return null;
};

// Sets the rule's delay fields on `payload`. The API rejects the wait params when the feature is
// off (existing values are kept server-side); the appointment lead time is not a wait.
const applyDelay = payload => {
  if (isAppointmentRule.value) {
    payload.execution_delay = resolvedDelay();
    payload.execution_delay_trigger = null;
  } else if (!allowsDelayedExecution.value) {
    delete payload.execution_delay;
    delete payload.execution_delay_trigger;
  } else {
    payload.execution_delay = resolvedDelay();
    if (!isDelayed.value) payload.execution_delay_trigger = null;
  }
  return payload;
};

// Kept in step on the rule too, for editors that save as they go (the flow builder).
watch([isDelayed, delayMinutes, appointmentHours, isAppointmentEvent], () => {
  if (!automation.value) return;
  if (!allowsDelayedExecution.value && !isAppointmentRule.value) return;
  applyDelay(automation.value);
});

const getTranslatedAttributes = (type, event) => {
  return getAttributes(type, event).map(attribute => {
    const skipTranslation =
      attribute.customAttributeType ||
      ['contact_custom_attribute', 'conversation_custom_attribute'].includes(
        attribute.key
      );
    return {
      ...attribute,
      name: skipTranslation
        ? attribute.name
        : t(`AUTOMATION.ATTRIBUTES.${attribute.name}`),
    };
  });
};

const eventName = computed(() => automation.value?.event_name);

const funnelStages = useMapGetter('funnelStages/getFunnelStages');

// The loss reason only means something on a lost conversation, so it is
// offered once a condition picks a stage that asks for one (Perdido) — and
// kept for a rule that already uses it.
const offersLossReason = computed(() =>
  offersLossReasonCondition(automation.value?.conditions, funnelStages.value)
);

const filterTypes = computed(() => {
  const event = eventName.value;
  if (!event || !props.automationTypes[event]) return [];

  const attributes = getTranslatedAttributes(
    props.automationTypes,
    event
  ).filter(
    attr =>
      (attr.key !== 'loss_reason_id' || offersLossReason.value) &&
      (attr.key !== FLOW_ACTIVE_CONDITION.key || isFlowBuilderEnabled.value)
  );

  return attributes.map(attr => {
    if (attr.disabled) {
      return { value: attr.key, label: attr.name, disabled: true };
    }

    const mappedInputType = INPUT_TYPE_MAP[attr.inputType] || 'plainText';
    const options = props.getConditionDropdownValues(attr.key) || [];

    const filterOperators = (attr.filterOperators || []).map(op => {
      const enriched = operators.value[op.value];
      if (enriched) return enriched;
      return {
        value: op.value,
        label: t(`FILTER.OPERATOR_LABELS.${op.value}`),
        hasInput: true,
        inputOverride: null,
        icon: h('span', { class: 'i-ph-equals-bold !text-n-blue-11' }),
      };
    });

    return {
      attributeKey: attr.key,
      value: attr.key,
      attributeName: attr.name,
      label: attr.name,
      inputType: mappedInputType,
      // Automations keep the funnel stage in an array.
      multiple: mappedInputType === 'funnelStage',
      options,
      filterOperators,
      dataType: 'text',
      attributeModel: attr.customAttributeType || 'standard',
    };
  });
});

// A rule saved with a flow event keeps showing it, even once the flag is off.
const automationRuleEvents = computed(() =>
  AUTOMATION_RULE_EVENTS.filter(
    ({ key }) =>
      !FLOW_BUILDER_EVENTS.includes(key) ||
      isFlowBuilderEnabled.value ||
      key === eventName.value
  ).map(event => ({
    ...event,
    value: t(`AUTOMATION.EVENTS.${event.value}`),
  }))
);

const syncCustomAttributeTypes = () => {
  automation.value.conditions.forEach(condition => {
    const filterType = filterTypes.value.find(
      ft => ft.attributeKey === condition.attribute_key
    );
    condition.custom_attribute_type =
      filterType?.attributeModel === 'standard'
        ? ''
        : filterType?.attributeModel || '';
  });
};

// Errors of the run type and the wait (`execution_delay`, `appointment_hours`) on top of the
// conditions' own row validation.
const validate = () => {
  const conditionsValid =
    (isDelayed.value
      ? waitConditionRef
      : instantTriggerRef
    ).value?.validate() ?? true;
  const errors = {};
  if (allowsDelayedExecution.value && executionDelayInvalid.value) {
    errors.execution_delay = true;
  }
  if (isAppointmentRule.value && appointmentHoursInvalid.value) {
    errors.appointment_hours = true;
  }
  return { conditionsValid, errors };
};

const resetValidation = () => {
  instantTriggerRef.value?.resetValidation();
  waitConditionRef.value?.resetValidation();
};

// The event is passed with the delay because an appointment rule's delay is its lead time, not a
// wait: it opens as an instant rule with the hours filled in.
const open = (executionDelay = null, event = null) => {
  resetValidation();
  const opensAppointmentRule = event === APPOINTMENT_UPCOMING_EVENT;
  appointmentHours.value =
    opensAppointmentRule && executionDelay
      ? executionDelay / 60
      : DEFAULT_APPOINTMENT_LEAD_HOURS;
  syncDelayState(opensAppointmentRule ? null : executionDelay);
};

defineExpose({
  open,
  validate,
  resetValidation,
  applyDelay,
  syncCustomAttributeTypes,
});
</script>

<template>
  <div class="flex flex-col w-full gap-6">
    <AutomationRunTypeSelector
      v-if="allowsDelayedExecution && !lockedRunType"
      v-model="isDelayed"
    />
    <AutomationWaitCondition
      v-if="isDelayed"
      :key="waitSectionKey"
      ref="waitConditionRef"
      v-model:event-name="automation.event_name"
      v-model:conditions="automation.conditions"
      v-model:delay-trigger="automation.execution_delay_trigger"
      v-model:delay="delayMinutes"
      v-model:unit="delayUnit"
      :status-options="statusOptions"
      :inbox-options="inboxOptions"
      :filter-types="filterTypes"
      :remove-filter="removeFilter"
      :is-saved-wait="isSavedWait"
      :locked-trigger="lockedWaitTrigger"
      :delay-read-only="Boolean(lockedRunType) && !allowsDelayedExecution"
      :has-error="Boolean(errors.execution_delay)"
    />
    <AutomationInstantTrigger
      v-else
      ref="instantTriggerRef"
      v-model:event-name="automation.event_name"
      v-model:conditions="automation.conditions"
      :events="automationRuleEvents"
      :filter-types="filterTypes"
      :errors="errors"
      :show-reset-message="showResetMessage"
      :hide-event="Boolean(lockedRunType)"
      :append-new-condition="appendNewCondition"
      :remove-filter="removeFilter"
      :on-event-change="onEventChange"
    >
      <template v-if="isAppointmentEvent" #event-details>
        <div class="flex flex-col gap-2">
          <NextInput
            v-model="appointmentHours"
            type="number"
            :min="String(MIN_APPOINTMENT_LEAD_HOURS)"
            :max="String(MAX_APPOINTMENT_LEAD_HOURS)"
            :label="$t('AUTOMATION.APPOINTMENT_UPCOMING.HOURS_LABEL')"
            :message="
              errors.appointment_hours
                ? $t('AUTOMATION.APPOINTMENT_UPCOMING.HOURS_ERROR')
                : $t('AUTOMATION.APPOINTMENT_UPCOMING.HOURS_HELP')
            "
            :message-type="errors.appointment_hours ? 'error' : 'info'"
          />
          <p class="mb-0 text-xs text-n-amber-11">
            {{ $t('AUTOMATION.APPOINTMENT_UPCOMING.DUPLICATE_REMINDER_HINT') }}
          </p>
        </div>
      </template>
    </AutomationInstantTrigger>
  </div>
</template>
