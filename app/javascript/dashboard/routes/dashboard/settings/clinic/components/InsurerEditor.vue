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
// plans listed. An excluded plan needs the reason the AI gives the patient. `procedures_scope` all =
// it covers every procedure of the unit except the procedures listed as not covered. The card rule
// (digits, validity required) is checked on the patients' insurance cards. The payment term (days
// after the month of the appointments) sets when the insurer's monthly charge is due in Financeiro.
const props = defineProps({
  insurer: { type: Object, required: true },
  procedures: { type: Array, default: () => [] },
  disabled: { type: Boolean, default: false },
  isSaving: { type: Boolean, default: false },
});

const emit = defineEmits(['save', 'cancel']);
const { t } = useI18n();
const { isConnected: erpConnected } = useErpCatalog();

const draft = ref({
  ...props.insurer,
  plans: (props.insurer.plans || []).map(plan => ({ ...plan })),
  procedures_scope: props.insurer.procedures_scope || 'listed',
  procedure_exclusions: (props.insurer.procedure_exclusions || []).map(
    exclusion => ({ ...exclusion })
  ),
});

const coversAllProcedures = computed({
  get: () => draft.value.procedures_scope === 'all',
  set: value => {
    draft.value.procedures_scope = value ? 'all' : 'listed';
  },
});

// Saved exclusions taken out of the list: sent with `_destroy` on save, restored if picked again.
const removedExclusions = ref([]);

const procedureName = id =>
  props.procedures.find(procedure => procedure.id === id)?.name || '';

const exclusionOptions = computed(() => {
  const taken = draft.value.procedure_exclusions.map(
    exclusion => exclusion.clinic_procedure_id
  );
  return props.procedures
    .filter(procedure => procedure.active && !taken.includes(procedure.id))
    .map(procedure => ({ value: procedure.id, label: procedure.name }));
});

const newExclusion = ref('');

const addExclusion = id => {
  if (!id) return;
  const removed = removedExclusions.value.find(
    exclusion => exclusion.clinic_procedure_id === id
  );
  removedExclusions.value = removedExclusions.value.filter(
    exclusion => exclusion !== removed
  );
  draft.value.procedure_exclusions.push(
    removed || { clinic_procedure_id: id, notes: '' }
  );
  newExclusion.value = '';
};

const removeExclusion = exclusion => {
  draft.value.procedure_exclusions = draft.value.procedure_exclusions.filter(
    item => item !== exclusion
  );
  if (exclusion.id) removedExclusions.value.push(exclusion);
};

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
    procedure_exclusions: [
      ...draft.value.procedure_exclusions,
      ...removedExclusions.value.map(({ id }) => ({ id, _destroy: true })),
    ],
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
    <div class="grid grid-cols-1 gap-3 md:grid-cols-4">
      <Input
        v-model="draft.card_min_digits"
        type="number"
        :label="t('CLINIC_SETTINGS.INSURANCE.CARD_MIN_DIGITS')"
        :disabled="disabled"
      />
      <Input
        v-model="draft.card_max_digits"
        type="number"
        :label="t('CLINIC_SETTINGS.INSURANCE.CARD_MAX_DIGITS')"
        :disabled="disabled"
      />
      <label class="flex items-center gap-2 text-sm text-n-slate-12 md:pt-6">
        <Switch v-model="draft.card_validity_required" :disabled="disabled" />
        {{ t('CLINIC_SETTINGS.INSURANCE.CARD_VALIDITY_REQUIRED') }}
      </label>
      <Input
        v-model="draft.payment_term_days"
        type="number"
        :label="t('CLINIC_SETTINGS.INSURANCE.PAYMENT_TERM_DAYS')"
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
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="coversAllProcedures" :disabled="disabled" />
        {{ t('CLINIC_SETTINGS.INSURANCE.ALL_PROCEDURES') }}
      </label>
      <p class="mb-0 text-xs text-n-slate-11">
        {{
          coversAllProcedures
            ? t('CLINIC_SETTINGS.INSURANCE.ALL_PROCEDURES_ON')
            : t('CLINIC_SETTINGS.INSURANCE.ALL_PROCEDURES_OFF')
        }}
      </p>
      <template v-if="coversAllProcedures">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('CLINIC_SETTINGS.INSURANCE.NOT_COVERED') }}
        </span>
        <p
          v-if="!draft.procedure_exclusions.length"
          class="mb-0 text-xs text-n-slate-11"
        >
          {{ t('CLINIC_SETTINGS.INSURANCE.NO_EXCLUSIONS') }}
        </p>
        <div
          v-for="exclusion in draft.procedure_exclusions"
          :key="exclusion.id || `new-${exclusion.clinic_procedure_id}`"
          class="flex flex-wrap items-center gap-2 py-2 border-b border-n-weak"
        >
          <span class="text-sm text-n-slate-12 min-w-40">
            {{
              exclusion.procedure_name ||
              procedureName(exclusion.clinic_procedure_id)
            }}
          </span>
          <Input
            v-model="exclusion.notes"
            class="flex-1"
            :placeholder="t('CLINIC_SETTINGS.INSURANCE.EXCLUSION_NOTES')"
            :disabled="disabled"
          />
          <Button
            v-if="!disabled"
            icon="i-lucide-trash-2"
            variant="ghost"
            color="ruby"
            size="sm"
            :aria-label="t('CLINIC_SETTINGS.INSURANCE.REMOVE_EXCLUSION')"
            @click="removeExclusion(exclusion)"
          />
        </div>
        <Select
          v-if="!disabled && exclusionOptions.length"
          v-model="newExclusion"
          :options="exclusionOptions"
          :placeholder="t('CLINIC_SETTINGS.INSURANCE.ADD_EXCLUSION')"
          @update:model-value="addExclusion"
        />
      </template>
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
