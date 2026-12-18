<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';

const emit = defineEmits(['openMedicalRecord']);
// The medical record fields of the Prontuário Auris (Padrão plan): record number (read-only,
// given by the server), sex, social name, address and alerts. Edits the same form as PatientForm.
// The record number opens the patient's electronic medical record (`openMedicalRecord`).
const patient = defineModel({ type: Object, required: true });
const { t } = useI18n();

const sexOptions = computed(() =>
  ['female', 'male', 'other', 'not_informed'].map(value => ({
    value,
    label: t(`PATIENT_PAGE.RECORD.SEX_OPTIONS.${value.toUpperCase()}`),
  }))
);

const addressFields = [
  { key: 'zipCode', label: 'ZIP_CODE' },
  { key: 'street', label: 'STREET', wide: true },
  { key: 'addressNumber', label: 'ADDRESS_NUMBER' },
  { key: 'complement', label: 'COMPLEMENT' },
  { key: 'neighborhood', label: 'NEIGHBORHOOD' },
  { key: 'city', label: 'CITY' },
  { key: 'state', label: 'STATE' },
];
</script>

<template>
  <div class="grid w-full grid-cols-1 gap-3 sm:grid-cols-2">
    <button
      v-if="patient.recordNumber"
      type="button"
      class="flex items-center self-start gap-1 p-0 text-sm text-left text-n-blue-11 hover:underline sm:col-span-2 justify-self-start"
      @click="emit('openMedicalRecord')"
    >
      <span class="i-lucide-file-heart size-4 shrink-0" />
      {{ t('PATIENT_PAGE.RECORD.NUMBER', { number: patient.recordNumber }) }}
    </button>
    <div class="flex flex-col gap-1">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('PATIENT_PAGE.RECORD.SEX') }}
      </span>
      <Select
        v-model="patient.sex"
        :options="sexOptions"
        :placeholder="t('PATIENT_PAGE.RECORD.SEX_PLACEHOLDER')"
      />
    </div>
    <Input
      v-model="patient.socialName"
      :label="t('PATIENT_PAGE.RECORD.SOCIAL_NAME')"
      class="w-full"
    />
    <Input
      v-for="field in addressFields"
      :key="field.key"
      v-model="patient[field.key]"
      :label="t(`PATIENT_PAGE.RECORD.${field.label}`)"
      class="w-full"
      :class="{ 'sm:col-span-2': field.wide }"
    />
    <TextArea
      v-model="patient.alerts"
      :label="t('PATIENT_PAGE.RECORD.ALERTS')"
      :placeholder="t('PATIENT_PAGE.RECORD.ALERTS_PLACEHOLDER')"
      :max-length="2000"
      auto-height
      class="w-full sm:col-span-2"
    />
  </div>
</template>
