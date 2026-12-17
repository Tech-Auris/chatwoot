<script setup>
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import { formatCpf, isValidCpf } from 'shared/helpers/patientHelper';

defineProps({ hideHealthInsurance: { type: Boolean, default: false } });
// The patient's fields (toPatientForm), on the contact screen and in Prontuário → Pacientes.
// `hideHealthInsurance`: the patient has insurance cards (Prontuário Auris), so the free text goes.
const patient = defineModel({ type: Object, required: true });
const { t } = useI18n();
// The ERP id only exists for clinics on an external ERP: kept as is, just not shown otherwise.
const { hasExternalErp } = useErpPlan();

const cpfInvalid = () => !!patient.value.cpf && !isValidCpf(patient.value.cpf);
</script>

<template>
  <div class="grid w-full grid-cols-1 gap-3 sm:grid-cols-2">
    <Input
      v-model="patient.name"
      :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.NAME')"
      class="w-full sm:col-span-2"
    />
    <Input
      :model-value="patient.cpf"
      :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.CPF')"
      :message="cpfInvalid() ? t('CONTACTS_LAYOUT.PATIENTS.CPF_INVALID') : ''"
      :message-type="cpfInvalid() ? 'error' : 'info'"
      class="w-full"
      @update:model-value="value => (patient.cpf = formatCpf(value))"
    />
    <Input
      v-model="patient.birthDate"
      type="date"
      :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.BIRTH_DATE')"
      class="w-full"
    />
    <Input
      v-model="patient.phoneNumber"
      type="tel"
      :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.PHONE_NUMBER')"
      class="w-full"
    />
    <Input
      v-model="patient.email"
      type="email"
      :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.EMAIL')"
      class="w-full"
    />
    <Input
      v-if="!hideHealthInsurance"
      v-model="patient.healthInsurance"
      :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.HEALTH_INSURANCE')"
      class="w-full"
    />
    <Input
      v-if="hasExternalErp"
      v-model="patient.erpPatientId"
      :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.ERP_PATIENT_ID')"
      class="w-full"
    />
    <TextArea
      v-model="patient.patientNotes"
      :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.PATIENT_NOTES')"
      :max-length="5000"
      auto-height
      class="w-full sm:col-span-2"
    />
  </div>
</template>
