<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import { useEmitter } from 'dashboard/composables/emitter';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import PatientsAPI from 'dashboard/api/patients';
import Button from 'dashboard/components-next/button/Button.vue';
import SectionCard from 'dashboard/components-next/section-card/SectionCard.vue';
import PatientForm from './PatientForm.vue';
import {
  isValidCpf,
  toPatientForm,
  toPatientPayload,
} from 'shared/helpers/patientHelper';

// The contact's patient (one per contact for now): add, edit and remove.
const props = defineProps({
  contactId: { type: Number, required: true },
});

const { t } = useI18n();
const { checkFeatureAccess } = usePolicy();
// Without access to the patient data the name, CPF, birth date and notes arrive masked.
const canViewPii = checkFeatureAccess('contacts.view_pii');
const { hasExternalErp } = useErpPlan();

const patients = ref([]);
const savingKey = ref(null);
const confirmingKey = ref(null);
let newKey = 0;

const toForm = patient => toPatientForm(patient, canViewPii);

const load = async () => {
  const { data } = await PatientsAPI.forContact(props.contactId);
  patients.value = data.payload.map(toForm);
};

watch(() => props.contactId, load, { immediate: true });

// Someone else (the AI, another member) changed a patient of this contact: reload, keeping the
// patients being added here and not saved yet.
useEmitter(BUS_EVENTS.PATIENT_UPDATED, async ({ contact_ids: contactIds }) => {
  if (!contactIds.includes(props.contactId)) return;
  const unsaved = patients.value.filter(patient => !patient.id);
  await load();
  patients.value.push(...unsaved);
});

const addPatient = () => {
  newKey += 1;
  patients.value.push({
    ...toForm({}),
    key: `new-${newKey}`,
    contactId: props.contactId,
  });
};

const cpfInvalid = patient => !!patient.cpf && !isValidCpf(patient.cpf);

const errorMessage = error =>
  error.response?.data?.attributes?.includes('cpf')
    ? t('CONTACTS_LAYOUT.PATIENTS.CPF_INVALID')
    : error.response?.data?.error ||
      error.response?.data?.message ||
      t('CONTACTS_LAYOUT.PATIENTS.ERROR_MESSAGE');

const save = async patient => {
  if (!patient.name.trim() || cpfInvalid(patient)) return;
  const payload = toPatientPayload(patient);
  savingKey.value = patient.key;
  try {
    const { data } = patient.id
      ? await PatientsAPI.update(patient.id, payload)
      : await PatientsAPI.create(payload);
    Object.assign(patient, toForm(data.payload));
    useAlert(t('CONTACTS_LAYOUT.PATIENTS.SUCCESS_MESSAGE'));
  } catch (error) {
    useAlert(errorMessage(error));
  } finally {
    savingKey.value = null;
  }
};

const remove = async patient => {
  if (confirmingKey.value !== patient.key) {
    confirmingKey.value = patient.key;
    return;
  }
  confirmingKey.value = null;
  try {
    if (patient.id) await PatientsAPI.delete(patient.id);
    patients.value = patients.value.filter(item => item.key !== patient.key);
    useAlert(t('CONTACTS_LAYOUT.PATIENTS.DELETE_SUCCESS'));
  } catch (error) {
    useAlert(errorMessage(error));
  }
};
</script>

<template>
  <SectionCard
    :title="t('CONTACTS_LAYOUT.PATIENTS.TITLE')"
    icon="i-lucide-heart-pulse"
    class="w-full"
  >
    <template v-if="canViewPii && !patients.length" #actions>
      <Button
        :label="t('CONTACTS_LAYOUT.PATIENTS.ADD')"
        icon="i-lucide-plus"
        size="sm"
        variant="faded"
        color="slate"
        @click="addPatient"
      />
    </template>
    <div class="flex flex-col gap-3">
      <p v-if="!patients.length" class="mb-0 text-sm text-n-slate-11">
        {{ t('CONTACTS_LAYOUT.PATIENTS.EMPTY') }}
      </p>
      <div
        v-for="(patient, index) in patients"
        :key="patient.key"
        class="flex flex-col w-full gap-3 p-3 border rounded-control border-n-weak"
      >
        <template v-if="canViewPii">
          <PatientForm v-model="patients[index]" />
          <div class="flex items-center gap-2">
            <Button
              :label="t('CONTACTS_LAYOUT.PATIENTS.SAVE')"
              size="sm"
              :is-loading="savingKey === patient.key"
              :disabled="!patient.name.trim() || cpfInvalid(patient)"
              @click="save(patient)"
            />
            <Button
              :label="
                confirmingKey === patient.key
                  ? t('CONTACTS_LAYOUT.PATIENTS.CONFIRM_DELETE')
                  : t('CONTACTS_LAYOUT.PATIENTS.DELETE')
              "
              size="sm"
              variant="ghost"
              color="ruby"
              @click="remove(patient)"
            />
          </div>
        </template>
        <div v-else class="flex flex-col gap-1 text-sm text-n-slate-11">
          <span class="font-medium text-n-slate-12">{{ patient.name }}</span>
          <span v-if="patient.healthInsurance">
            {{
              t('CONTACT_PANEL.PATIENTS.ITEM', {
                label: t('CONTACTS_LAYOUT.PATIENTS.FORM.HEALTH_INSURANCE'),
                value: patient.healthInsurance,
              })
            }}
          </span>
          <span v-if="hasExternalErp && patient.erpPatientId">
            {{
              t('CONTACT_PANEL.PATIENTS.ITEM', {
                label: t('CONTACTS_LAYOUT.PATIENTS.FORM.ERP_PATIENT_ID'),
                value: patient.erpPatientId,
              })
            }}
          </span>
        </div>
      </div>
    </div>
  </SectionCard>
</template>
