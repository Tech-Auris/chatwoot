<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import ErpItemPicker from 'dashboard/components-next/clinic/ErpItemPicker.vue';
import { useErpCatalog } from 'dashboard/composables/useErpCatalog';
import { PRICE_STATES, toCents, fromCents } from '../helpers';

// One procedure. The price is a state (value, on request, free); TUSS only shows with the ERP.
const props = defineProps({
  procedure: { type: Object, required: true },
  categories: { type: Array, required: true },
  showTuss: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
  isSaving: { type: Boolean, default: false },
});

const emit = defineEmits(['save', 'cancel']);
const { t } = useI18n();
const { isConnected: erpConnected } = useErpCatalog();

const draft = ref({
  ...props.procedure,
  price: fromCents(props.procedure.base_price_cents),
  duration_minutes: props.procedure.duration_minutes ?? '',
  clinic_procedure_category_id:
    props.procedure.clinic_procedure_category_id ?? '',
});

const categoryOptions = computed(() => [
  { value: '', label: t('CLINIC_SETTINGS.PROCEDURES.NO_CATEGORY') },
  ...props.categories.map(category => ({
    value: category.id,
    label: category.display_name,
  })),
]);
const priceOptions = computed(() =>
  PRICE_STATES.map(value => ({
    value,
    label: t(`CLINIC_SETTINGS.PROCEDURES.PRICE_STATE.${value.toUpperCase()}`),
  }))
);

const TEXT_FIELDS = ['description', 'patient_guidance', 'notes'];
// What the AI reads goes with the price (patient guidance); internal notes have no help.
const HELP = {
  description: 'PROCEDURE.DESCRIPTION',
  patient_guidance: 'PROCEDURE.NOTES',
  ai_bookable: 'PROCEDURE.AI_BOOKABLE',
  requires_specific_professional: 'PROCEDURE.REQUIRES_PROFESSIONAL',
  active: 'PROCEDURE.ACTIVE',
};

const save = () => {
  const { price, ...rest } = draft.value;
  emit('save', {
    ...rest,
    base_price_cents: rest.price_state === 'amount' ? toCents(price) : null,
    duration_minutes:
      rest.duration_minutes === '' ? null : Number(rest.duration_minutes),
    clinic_procedure_category_id: rest.clinic_procedure_category_id || null,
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
          help-key="PROCEDURE.NAME"
          for="clinic-procedure-name"
        />
        <Input
          id="clinic-procedure-name"
          v-model="draft.name"
          :disabled="disabled"
        />
      </div>
      <label class="flex flex-col gap-1 text-sm text-n-slate-12">
        <span>
          {{ t('CLINIC_SETTINGS.PROCEDURES.CATEGORY') }}
          <FieldHelp help-key="PROCEDURE.CATEGORY" />
        </span>
        <Select
          v-model="draft.clinic_procedure_category_id"
          class="!w-full [&>select]:w-full"
          :options="categoryOptions"
          :disabled="disabled"
        />
      </label>
      <div class="flex flex-col min-w-0 gap-1">
        <FieldHelpLabel
          :label="t('CLINIC_SETTINGS.PROCEDURES.DURATION')"
          help-key="PROCEDURE.DURATION"
          for="clinic-procedure-duration"
        />
        <Input
          id="clinic-procedure-duration"
          v-model="draft.duration_minutes"
          type="number"
          min="1"
          :message="
            draft.duration_minutes === ''
              ? t('CLINIC_SETTINGS.PROCEDURES.NO_DURATION')
              : ''
          "
          :message-type="draft.duration_minutes === '' ? 'error' : 'info'"
          :disabled="disabled"
        />
      </div>
    </div>
    <div class="grid grid-cols-1 gap-3 md:grid-cols-3">
      <label class="flex flex-col gap-1 text-sm text-n-slate-12">
        <span>
          {{ t('CLINIC_SETTINGS.PROCEDURES.PRICE') }}
          <FieldHelp help-key="SETUP.PRICE" />
        </span>
        <Select
          v-model="draft.price_state"
          class="!w-full [&>select]:w-full"
          :options="priceOptions"
          :disabled="disabled"
        />
      </label>
      <div
        v-if="draft.price_state === 'amount'"
        class="flex flex-col min-w-0 gap-1"
      >
        <FieldHelpLabel
          :label="t('CLINIC_SETTINGS.PROCEDURES.BASE_PRICE')"
          help-key="PROCEDURE.BASE_PRICE"
          for="clinic-procedure-base-price"
        />
        <Input
          id="clinic-procedure-base-price"
          v-model="draft.price"
          placeholder="350,00"
          :disabled="disabled"
        />
      </div>
      <Input
        v-model="draft.price_note"
        :label="t('CLINIC_SETTINGS.PROCEDURES.PRICE_NOTE')"
        :disabled="disabled"
      />
    </div>
    <div class="grid grid-cols-1 gap-3 md:grid-cols-2">
      <ErpItemPicker
        v-if="erpConnected"
        v-model:code="draft.integration_code"
        v-model:name="draft.integration_name"
        category="procedures"
        :disabled="disabled"
      />
      <div v-else class="flex flex-col min-w-0 gap-1">
        <FieldHelpLabel
          :label="t('CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE')"
          help-key="PROCEDURE.INTEGRATION"
          for="clinic-procedure-integration"
        />
        <Input
          id="clinic-procedure-integration"
          v-model="draft.integration_code"
          :disabled="disabled"
        />
      </div>
      <div v-if="showTuss" class="flex flex-col min-w-0 gap-1">
        <FieldHelpLabel
          :label="t('CLINIC_SETTINGS.PROCEDURES.TUSS')"
          help-key="PROCEDURE.TUSS_CODE"
          for="clinic-procedure-tuss"
        />
        <Input
          id="clinic-procedure-tuss"
          v-model="draft.tuss_code"
          :disabled="disabled"
        />
      </div>
    </div>
    <label
      v-for="field in TEXT_FIELDS"
      :key="field"
      class="flex flex-col gap-1 text-sm text-n-slate-12"
    >
      <span>
        {{ t(`CLINIC_SETTINGS.PROCEDURES.${field.toUpperCase()}`) }}
        <FieldHelp v-if="HELP[field]" :help-key="HELP[field]" />
      </span>
      <TextArea v-model="draft[field]" :disabled="disabled" />
    </label>
    <div class="flex flex-wrap gap-6">
      <label
        v-for="flag in [
          'ai_bookable',
          'requires_specific_professional',
          'active',
        ]"
        :key="flag"
        class="flex items-center gap-2 text-sm text-n-slate-12"
      >
        <Switch v-model="draft[flag]" :disabled="disabled" />
        {{ t(`CLINIC_SETTINGS.PROCEDURES.${flag.toUpperCase()}`) }}
        <FieldHelp :help-key="HELP[flag]" />
      </label>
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
