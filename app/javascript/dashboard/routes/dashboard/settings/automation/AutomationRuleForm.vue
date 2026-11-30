<script setup>
import { ref, computed, nextTick, useTemplateRef, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAccount } from 'dashboard/composables/useAccount';
import NextButton from 'dashboard/components-next/button/Button.vue';
import SidePanel from 'dashboard/components-next/side-panel/SidePanel.vue';
import { generateAutomationPayload } from 'dashboard/helper/automationHelper';
import { provideDropdownTeleport } from 'dashboard/components-next/dropdown-menu/base/provider';
import { isEmptyValue, validateAutomation } from 'dashboard/helper/validations';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { AUTOMATION_ACTION_TYPES, FLOW_BUILDER_ACTIONS } from './constants';
import AutomationTriggerSection from './components/AutomationTriggerSection.vue';
import AutomationActions from './components/AutomationActions.vue';

const props = defineProps({
  mode: {
    type: String,
    required: true,
    validator: value => ['create', 'edit'].includes(value),
  },
  automationTypes: {
    type: Object,
    required: true,
  },
  getConditionDropdownValues: {
    type: Function,
    required: true,
  },
  getActionDropdownValues: {
    type: Function,
    required: true,
  },
  appendNewCondition: {
    type: Function,
    required: true,
  },
  appendNewAction: {
    type: Function,
    required: true,
  },
  removeFilter: {
    type: Function,
    required: true,
  },
  removeAction: {
    type: Function,
    required: true,
  },
  resetAction: {
    type: Function,
    required: true,
  },
  onEventChange: {
    type: Function,
    required: true,
  },
});

const emit = defineEmits(['save']);
const automation = defineModel('automation', { type: Object, default: null });

const { t } = useI18n();
const { isCloudFeatureEnabled } = useAccount();

provideDropdownTeleport();

const panelRef = ref(null);
const triggerSectionRef = useTemplateRef('triggerSectionRef');
const errors = ref({});

const isEditMode = computed(() => props.mode === 'edit');

const isFlowBuilderEnabled = computed(() =>
  isCloudFeatureEnabled(FEATURE_FLAGS.FLOW_BUILDER)
);

const titleKey = computed(() =>
  isEditMode.value ? 'AUTOMATION.EDIT.TITLE' : 'AUTOMATION.ADD.TITLE'
);
const cancelKey = computed(() =>
  isEditMode.value
    ? 'AUTOMATION.EDIT.CANCEL_BUTTON_TEXT'
    : 'AUTOMATION.ADD.CANCEL_BUTTON_TEXT'
);
const submitKey = computed(() =>
  isEditMode.value ? 'AUTOMATION.EDIT.SUBMIT' : 'AUTOMATION.ADD.SUBMIT'
);

const hasAutomationMutated = computed(() => {
  return Boolean(
    !isEmptyValue(automation.value?.conditions[0]?.values) ||
      automation.value?.actions[0]?.action_params?.length
  );
});

const automationActionTypes = computed(() => {
  const actionTypes = AUTOMATION_ACTION_TYPES.filter(
    ({ key }) =>
      (key !== 'add_sla' || isCloudFeatureEnabled('sla')) &&
      (!FLOW_BUILDER_ACTIONS.includes(key) || isFlowBuilderEnabled.value)
  );

  return actionTypes.map(action => ({
    ...action,
    label: t(`AUTOMATION.ACTIONS.${action.label}`),
  }));
});

watch(
  () => automation.value,
  () => {
    if (Object.keys(errors.value).length) {
      errors.value = {};
    }
  },
  { deep: true }
);

const resetValidation = () => {
  errors.value = {};
  triggerSectionRef.value?.resetValidation();
};

// The trigger section mounts with the rule (`v-if="automation"`), so it opens a tick later, once
// the rule given to the form has reached it.
const open = async (executionDelay = null, event = null) => {
  resetValidation();
  panelRef.value?.open();
  await nextTick();
  triggerSectionRef.value?.open(executionDelay, event);
};

const close = () => {
  resetValidation();
  panelRef.value?.close();
};

const emitSaveAutomation = () => {
  triggerSectionRef.value.syncCustomAttributeTypes();
  const { conditionsValid, errors: triggerErrors } =
    triggerSectionRef.value.validate();
  errors.value = { ...validateAutomation(automation.value), ...triggerErrors };
  if (Object.keys(errors.value).length === 0 && conditionsValid) {
    const payload = triggerSectionRef.value.applyDelay(
      generateAutomationPayload(automation.value)
    );
    emit('save', payload, props.mode);
  }
};

defineExpose({ open, close });
</script>

<template>
  <SidePanel ref="panelRef" width="lg" :title="$t(titleKey)">
    <div v-if="automation" class="flex flex-col w-full gap-6">
      <div class="flex flex-col">
        <woot-input
          v-model="automation.name"
          :label="$t('AUTOMATION.ADD.FORM.NAME.LABEL')"
          type="text"
          :class="{ error: errors.name }"
          :error="errors.name ? $t('AUTOMATION.ADD.FORM.NAME.ERROR') : ''"
          :placeholder="$t('AUTOMATION.ADD.FORM.NAME.PLACEHOLDER')"
        />
        <woot-input
          v-model="automation.description"
          :label="$t('AUTOMATION.ADD.FORM.DESC.LABEL')"
          type="text"
          :class="{ error: errors.description }"
          :error="
            errors.description ? $t('AUTOMATION.ADD.FORM.DESC.ERROR') : ''
          "
          :placeholder="$t('AUTOMATION.ADD.FORM.DESC.PLACEHOLDER')"
        />
      </div>
      <AutomationTriggerSection
        ref="triggerSectionRef"
        v-model:automation="automation"
        :automation-types="automationTypes"
        :get-condition-dropdown-values="getConditionDropdownValues"
        :append-new-condition="appendNewCondition"
        :remove-filter="removeFilter"
        :on-event-change="onEventChange"
        :is-edit-mode="isEditMode"
        :show-reset-message="!isEditMode && hasAutomationMutated"
        :errors="errors"
      />
      <AutomationActions
        v-model="automation.actions"
        :action-types="automationActionTypes"
        :get-action-dropdown-values="getActionDropdownValues"
        :files="automation.files"
        :conditions="automation.conditions"
        :show-file-name="isEditMode"
        :errors="errors"
        :append-new-action="appendNewAction"
        :remove-action="removeAction"
        :reset-action="resetAction"
      />
    </div>
    <template #footer>
      <div class="flex flex-row justify-end w-full gap-2">
        <NextButton
          faded
          slate
          type="button"
          :label="$t(cancelKey)"
          @click="close"
        />
        <NextButton
          solid
          blue
          type="button"
          :label="$t(submitKey)"
          @click="emitSaveAutomation"
        />
      </div>
    </template>
  </SidePanel>
</template>
