<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import ErpItemPicker from 'dashboard/components-next/clinic/ErpItemPicker.vue';
import { useErpCatalog } from 'dashboard/composables/useErpCatalog';

// One insurer with its plans. `plans_scope` = every plan except the excluded ones, or only the
// plans listed. An excluded plan needs the reason the AI gives the patient.
const props = defineProps({
  insurer: { type: Object, required: true },
  disabled: { type: Boolean, default: false },
  isSaving: { type: Boolean, default: false },
});

const emit = defineEmits(['save', 'cancel']);
const { t } = useI18n();
const { isConnected: erpConnected } = useErpCatalog();

const draft = ref({
  ...props.insurer,
  plans: (props.insurer.plans || []).map(plan => ({ ...plan })),
});

const scopeOptions = computed(() =>
  ['all', 'listed'].map(value => ({
    value,
    label: t(`CLINIC_SETTINGS.INSURANCE.PLANS_SCOPE.${value.toUpperCase()}`),
  }))
);

// Plan inputs only carry placeholders: a header row holds their help.
const PLAN_COLUMNS = [
  { label: 'CLINIC_SETTINGS.INSURANCE.PLAN_NAME', help: 'INSURER.PLAN_NAME' },
  { label: 'CLINIC_SETTINGS.INSURANCE.PLAN_CODE', help: 'INSURER.PLAN_CODE' },
  { label: 'CLINIC_SETTINGS.INSURANCE.PLAN_KIND', help: 'INSURER.PLAN_KIND' },
  {
    label: 'CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE',
    help: 'INSURER.PLAN_INTEGRATION',
  },
];

// With the ERP connected the plan's code is picked below the plan, by name.
const planColumns = computed(() =>
  erpConnected.value ? PLAN_COLUMNS.slice(0, 3) : PLAN_COLUMNS
);
const planGrid = computed(() =>
  erpConnected.value ? 'md:grid-cols-3' : 'md:grid-cols-4'
);

const addPlan = () => {
  draft.value.plans.push({
    name: '',
    code: '',
    kind: '',
    integration_code: '',
    excluded: false,
    exclusion_reason: '',
    active: true,
  });
};

const save = () => {
  emit('save', {
    ...draft.value,
    plans: draft.value.plans.filter(plan => plan.id || plan.name.trim()),
  });
};
</script>

<template>
  <div
    class="flex flex-col gap-4 p-4 rounded-xl outline outline-1 outline-n-weak"
  >
    <div class="grid grid-cols-1 gap-3 md:grid-cols-3">
      <div class="flex flex-col min-w-0 gap-1">
        <FieldHelpLabel
          :label="t('CLINIC_SETTINGS.FIELDS.NAME')"
          help-key="INSURER.NAME"
          for="clinic-insurer-name"
        />
        <Input
          id="clinic-insurer-name"
          v-model="draft.name"
          :disabled="disabled"
        />
      </div>
      <div class="flex flex-col min-w-0 gap-1">
        <FieldHelpLabel
          :label="t('CLINIC_SETTINGS.INSURANCE.ANS_CODE')"
          help-key="INSURER.ANS_CODE"
          for="clinic-insurer-ans-code"
        />
        <Input
          id="clinic-insurer-ans-code"
          v-model="draft.ans_code"
          :disabled="disabled"
        />
      </div>
      <ErpItemPicker
        v-if="erpConnected"
        v-model:code="draft.integration_code"
        v-model:name="draft.integration_name"
        category="insurers"
        :disabled="disabled"
      />
      <Input
        v-else
        v-model="draft.integration_code"
        :label="t('CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE')"
        :disabled="disabled"
      />
    </div>
    <div class="flex flex-col min-w-0 gap-1">
      <FieldHelpLabel
        :label="t('CLINIC_SETTINGS.INSURANCE.NOTES')"
        help-key="INSURER.NOTES"
        for="clinic-insurer-notes"
      />
      <Input
        id="clinic-insurer-notes"
        v-model="draft.notes"
        :disabled="disabled"
      />
    </div>
    <div class="flex flex-wrap items-center gap-4">
      <span class="flex items-center">
        <Select
          v-model="draft.plans_scope"
          :options="scopeOptions"
          :disabled="disabled"
        />
        <FieldHelp help-key="SETUP.PLANS" />
      </span>
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="draft.active" :disabled="disabled" />
        {{ t('CLINIC_SETTINGS.INSURANCE.ACTIVE') }}
        <FieldHelp help-key="INSURER.ACTIVE" />
      </label>
    </div>

    <div class="flex flex-col gap-2">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('CLINIC_SETTINGS.INSURANCE.PLANS') }}
      </span>
      <div
        v-if="draft.plans.length"
        class="hidden gap-2 text-xs font-medium md:grid text-n-slate-11"
        :class="planGrid"
      >
        <span v-for="column in planColumns" :key="column.help">
          {{ t(column.label) }}
          <FieldHelp :help-key="column.help" />
        </span>
      </div>
      <div
        v-for="(plan, index) in draft.plans"
        :key="plan.id || `new-${index}`"
        class="flex flex-col gap-2 py-2 border-b border-n-weak"
      >
        <div class="grid grid-cols-1 gap-2" :class="planGrid">
          <Input
            v-model="plan.name"
            :placeholder="t('CLINIC_SETTINGS.INSURANCE.PLAN_NAME')"
            :disabled="disabled"
          />
          <Input
            v-model="plan.code"
            :placeholder="t('CLINIC_SETTINGS.INSURANCE.PLAN_CODE')"
            :disabled="disabled"
          />
          <Input
            v-model="plan.kind"
            :placeholder="t('CLINIC_SETTINGS.INSURANCE.PLAN_KIND')"
            :disabled="disabled"
          />
          <Input
            v-if="!erpConnected"
            v-model="plan.integration_code"
            :placeholder="t('CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE')"
            :disabled="disabled"
          />
        </div>
        <ErpItemPicker
          v-if="erpConnected && draft.integration_code"
          :key="draft.integration_code"
          v-model:code="plan.integration_code"
          v-model:name="plan.integration_name"
          category="plans"
          :insurer-code="draft.integration_code"
          :disabled="disabled"
        />
        <div class="flex flex-wrap items-center gap-4">
          <label class="flex items-center gap-2 text-sm text-n-slate-12">
            <Checkbox v-model="plan.excluded" :disabled="disabled" />
            {{ t('CLINIC_SETTINGS.INSURANCE.EXCLUDED') }}
          </label>
          <Input
            v-if="plan.excluded"
            v-model="plan.exclusion_reason"
            class="flex-1"
            :placeholder="t('CLINIC_SETTINGS.INSURANCE.EXCLUSION_REASON')"
            :message-type="plan.exclusion_reason ? 'info' : 'error'"
            :disabled="disabled"
          />
          <label class="flex items-center gap-2 text-sm text-n-slate-12">
            <Switch v-model="plan.active" :disabled="disabled" />
            {{ t('CLINIC_SETTINGS.INSURANCE.ACTIVE') }}
          </label>
        </div>
      </div>
      <Button
        v-if="!disabled"
        class="self-start"
        :label="t('CLINIC_SETTINGS.INSURANCE.ADD_PLAN')"
        icon="i-lucide-plus"
        variant="link"
        size="sm"
        @click="addPlan"
      />
    </div>

    <div v-if="!disabled" class="flex justify-end gap-2">
      <Button
        :label="t('CLINIC_SETTINGS.CANCEL')"
        variant="ghost"
        color="slate"
        size="sm"
        @click="emit('cancel')"
      />
      <Button
        :label="t('CLINIC_SETTINGS.SAVE')"
        :is-loading="isSaving"
        size="sm"
        @click="save"
      />
    </div>
  </div>
</template>
