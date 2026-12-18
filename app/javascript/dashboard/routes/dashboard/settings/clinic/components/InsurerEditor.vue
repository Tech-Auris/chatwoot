<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';

// One insurer with its plans. `plans_scope` = every plan except the excluded ones, or only the
// plans listed. An excluded plan needs the reason the AI gives the patient. The card rule (digits,
// validity required) is checked on the patients' insurance cards. The payment term (days after the
// month of the appointments) sets when the insurer's monthly charge is due in Financeiro.
const props = defineProps({
  insurer: { type: Object, required: true },
  disabled: { type: Boolean, default: false },
  isSaving: { type: Boolean, default: false },
});

const emit = defineEmits(['save', 'cancel']);
const { t } = useI18n();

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
      <Input
        v-model="draft.name"
        :label="t('CLINIC_SETTINGS.FIELDS.NAME')"
        :disabled="disabled"
      />
      <Input
        v-model="draft.ans_code"
        :label="t('CLINIC_SETTINGS.INSURANCE.ANS_CODE')"
        :disabled="disabled"
      />
      <Input
        v-model="draft.integration_code"
        :label="t('CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE')"
        :disabled="disabled"
      />
    </div>
    <Input
      v-model="draft.notes"
      :label="t('CLINIC_SETTINGS.INSURANCE.NOTES')"
      :disabled="disabled"
    />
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
      <Select
        v-model="draft.plans_scope"
        :options="scopeOptions"
        :disabled="disabled"
      />
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Switch v-model="draft.active" :disabled="disabled" />
        {{ t('CLINIC_SETTINGS.INSURANCE.ACTIVE') }}
      </label>
    </div>

    <div class="flex flex-col gap-2">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('CLINIC_SETTINGS.INSURANCE.PLANS') }}
      </span>
      <div
        v-for="(plan, index) in draft.plans"
        :key="plan.id || `new-${index}`"
        class="flex flex-col gap-2 py-2 border-b border-n-weak"
      >
        <div class="grid grid-cols-1 gap-2 md:grid-cols-4">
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
            v-model="plan.integration_code"
            :placeholder="t('CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE')"
            :disabled="disabled"
          />
        </div>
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
