<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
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

const draft = ref({
  ...props.procedure,
  price: fromCents(props.procedure.base_price_cents),
  duration_minutes: props.procedure.duration_minutes ?? '',
  clinic_procedure_category_id: props.procedure.clinic_procedure_category_id ?? '',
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
  <div class="flex flex-col gap-4 p-4 rounded-xl outline outline-1 outline-n-weak">
    <div class="grid grid-cols-1 gap-3 md:grid-cols-3">
      <Input
        v-model="draft.name"
        :label="t('CLINIC_SETTINGS.FIELDS.NAME')"
        :disabled="disabled"
      />
      <label class="flex flex-col gap-1 text-sm text-n-slate-12">
        {{ t('CLINIC_SETTINGS.PROCEDURES.CATEGORY') }}
        <Select
          v-model="draft.clinic_procedure_category_id"
          class="!w-full [&>select]:w-full"
          :options="categoryOptions"
          :disabled="disabled"
        />
      </label>
      <Input
        v-model="draft.duration_minutes"
        type="number"
        min="1"
        :label="t('CLINIC_SETTINGS.PROCEDURES.DURATION')"
        :message="
          draft.duration_minutes === ''
            ? t('CLINIC_SETTINGS.PROCEDURES.NO_DURATION')
            : ''
        "
        :message-type="draft.duration_minutes === '' ? 'error' : 'info'"
        :disabled="disabled"
      />
    </div>
    <div class="grid grid-cols-1 gap-3 md:grid-cols-3">
      <label class="flex flex-col gap-1 text-sm text-n-slate-12">
        {{ t('CLINIC_SETTINGS.PROCEDURES.PRICE') }}
        <Select
          v-model="draft.price_state"
          class="!w-full [&>select]:w-full"
          :options="priceOptions"
          :disabled="disabled"
        />
      </label>
      <Input
        v-if="draft.price_state === 'amount'"
        v-model="draft.price"
        :label="t('CLINIC_SETTINGS.PROCEDURES.BASE_PRICE')"
        placeholder="350,00"
        :disabled="disabled"
      />
      <Input
        v-model="draft.price_note"
        :label="t('CLINIC_SETTINGS.PROCEDURES.PRICE_NOTE')"
        :disabled="disabled"
      />
    </div>
    <div class="grid grid-cols-1 gap-3 md:grid-cols-2">
      <Input
        v-model="draft.integration_code"
        :label="t('CLINIC_SETTINGS.INSURANCE.INTEGRATION_CODE')"
        :disabled="disabled"
      />
      <Input
        v-if="showTuss"
        v-model="draft.tuss_code"
        :label="t('CLINIC_SETTINGS.PROCEDURES.TUSS')"
        :disabled="disabled"
      />
    </div>
    <label
      v-for="field in TEXT_FIELDS"
      :key="field"
      class="flex flex-col gap-1 text-sm text-n-slate-12"
    >
      {{ t(`CLINIC_SETTINGS.PROCEDURES.${field.toUpperCase()}`) }}
      <TextArea v-model="draft[field]" :disabled="disabled" />
    </label>
    <div class="flex flex-wrap gap-6">
      <label
        v-for="flag in ['ai_bookable', 'requires_specific_professional', 'active']"
        :key="flag"
        class="flex items-center gap-2 text-sm text-n-slate-12"
      >
        <Switch v-model="draft[flag]" :disabled="disabled" />
        {{ t(`CLINIC_SETTINGS.PROCEDURES.${flag.toUpperCase()}`) }}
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
