<script setup>
import { nextTick, onMounted, ref, useTemplateRef, watch } from 'vue';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { useAutomation } from 'dashboard/composables/useAutomation';
import { useEditableAutomation } from 'dashboard/composables/useEditableAutomation';
import { getDefaultConditions } from 'dashboard/helper/automationHelper';
import filterQueryGenerator from 'dashboard/helper/filterQueryGenerator';
import { provideDropdownTeleport } from 'dashboard/components-next/dropdown-menu/base/provider';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import AutomationTriggerSection from 'dashboard/routes/dashboard/settings/automation/components/AutomationTriggerSection.vue';
import { AUTOMATION_ACTION_TYPES } from 'dashboard/routes/dashboard/settings/automation/constants';

// The Início "Evento": the Automations' own event, conditions and wait editor. `trigger.event`
// keeps the rule exactly as the Automations save it (the backend runs it through a hidden rule).
const event = defineModel({ type: Object, required: true });

const store = useStore();
const allCustomAttributes = useMapGetter('attributes/getAttributes');
const {
  automation,
  automationTypes,
  onEventChange,
  getConditionDropdownValues,
  appendNewCondition,
  removeFilter,
  manifestCustomAttributes,
} = useAutomation();
const { formatAutomation } = useEditableAutomation();

provideDropdownTeleport();

const sectionRef = useTemplateRef('sectionRef');
const isReady = ref(false);

// The editor works on option objects ({ id, name }); the trigger keeps the ids, as the API does.
const toTriggerEvent = rule => ({
  event_name: rule.event_name,
  conditions: rule.conditions.length
    ? filterQueryGenerator(rule.conditions).payload
    : [],
  execution_delay: rule.execution_delay ?? null,
  execution_delay_trigger: rule.execution_delay_trigger ?? null,
});

const hydrate = () => {
  manifestCustomAttributes();
  const saved = event.value || {};
  const eventName = saved.event_name || 'conversation_created';
  const conditions = saved.conditions?.length
    ? saved.conditions
    : getDefaultConditions(eventName);
  automation.value = formatAutomation(
    {
      event_name: eventName,
      conditions,
      execution_delay: saved.execution_delay ?? null,
      execution_delay_trigger: saved.execution_delay_trigger ?? null,
      actions: [],
    },
    allCustomAttributes.value || [],
    automationTypes,
    AUTOMATION_ACTION_TYPES
  );
};

watch(
  automation,
  rule => {
    if (!isReady.value || !rule) return;
    sectionRef.value?.syncCustomAttributeTypes();
    event.value = toTriggerEvent(rule);
  },
  { deep: true }
);

// The saved ids only turn into options once the lists they point at are loaded.
onMounted(async () => {
  await Promise.allSettled(
    [
      'inboxes/get',
      'agents/get',
      'teams/get',
      'labels/get',
      'campaigns/get',
      'contacts/get',
      'attributes/get',
      'funnelStages/get',
      'pipelines/get',
      'lossReasons/get',
    ].map(action => store.dispatch(action))
  );
  hydrate();
  await nextTick();
  sectionRef.value?.open(
    automation.value.execution_delay,
    automation.value.event_name
  );
  await nextTick();
  isReady.value = true;
});
</script>

<template>
  <div v-if="!automation" class="flex justify-center py-4">
    <Spinner />
  </div>
  <AutomationTriggerSection
    v-else
    ref="sectionRef"
    v-model:automation="automation"
    :automation-types="automationTypes"
    :get-condition-dropdown-values="getConditionDropdownValues"
    :append-new-condition="appendNewCondition"
    :remove-filter="removeFilter"
    :on-event-change="onEventChange"
    is-edit-mode
  />
</template>
