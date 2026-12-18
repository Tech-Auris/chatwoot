<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import { useEmitter } from 'dashboard/composables/emitter';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import PatientsAPI from 'dashboard/api/patients';
import { formatCpf, describeBirthDate } from 'shared/helpers/patientHelper';

// Read-only list of the contact's patients for the conversation side panel. On the Prontuário
// Auris (Padrão plan) it also shows the record number and the patient's alerts, highlighted.
const props = defineProps({
  contactId: { type: Number, required: true },
});

const { t } = useI18n();
const { checkFeatureAccess } = usePolicy();
const canViewPii = checkFeatureAccess('contacts.view_pii');
const { isPadrao, hasExternalErp } = useErpPlan();

const patients = ref([]);

const birthDate = value => {
  const described = canViewPii && describeBirthDate(value);
  return described ? t('CONTACT_PANEL.PATIENTS.AGE', described) : value;
};

const details = patient =>
  [
    isPadrao.value &&
      patient.record_number && {
        label: t('CONTACT_PANEL.PATIENTS.RECORD_NUMBER'),
        value: patient.record_number,
      },
    patient.cpf && {
      label: t('CONTACT_PANEL.PATIENTS.CPF'),
      value: canViewPii ? formatCpf(patient.cpf) : patient.cpf,
    },
    patient.birth_date && {
      label: t('CONTACT_PANEL.PATIENTS.BIRTH_DATE'),
      value: birthDate(patient.birth_date),
    },
    patient.health_insurance && {
      label: t('CONTACT_PANEL.PATIENTS.HEALTH_INSURANCE'),
      value: patient.health_insurance,
    },
    hasExternalErp.value &&
      patient.patient_id_ERP && {
        label: t('CONTACT_PANEL.PATIENTS.ERP_PATIENT_ID'),
        value: patient.patient_id_ERP,
      },
  ].filter(Boolean);

const load = async () => {
  const { data } = await PatientsAPI.forContact(props.contactId);
  patients.value = data.payload;
};

watch(() => props.contactId, load, { immediate: true });
useEmitter(BUS_EVENTS.PATIENT_UPDATED, ({ contact_ids: contactIds }) => {
  if (contactIds.includes(props.contactId)) load();
});
</script>

<template>
  <div class="flex flex-col w-full gap-2" :class="{ hidden: !patients.length }">
    <span class="text-xs font-medium uppercase text-n-slate-11">
      {{ t('CONTACT_PANEL.PATIENTS.TITLE') }}
    </span>
    <div
      v-for="patient in patients"
      :key="patient.id"
      class="flex flex-col gap-0.5 px-2 py-1.5 rounded-lg bg-n-alpha-1"
    >
      <span class="text-sm font-medium text-n-slate-12">
        {{ patient.display_name }}
      </span>
      <span
        v-if="isPadrao && canViewPii && patient.alerts"
        class="flex items-start gap-1 px-2 py-1 my-0.5 text-xs font-medium rounded-md bg-n-amber-3 text-n-amber-11 whitespace-pre-line"
      >
        <span class="i-lucide-triangle-alert size-3.5 shrink-0 mt-px" />
        {{ patient.alerts }}
      </span>
      <span
        v-for="item in details(patient)"
        :key="item.label"
        class="text-xs text-n-slate-11"
      >
        {{ t('CONTACT_PANEL.PATIENTS.ITEM', item) }}
      </span>
    </div>
  </div>
</template>
