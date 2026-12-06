<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { usePolicy } from 'dashboard/composables/usePolicy';
import PatientsAPI from 'dashboard/api/patients';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import { formatCpf, isValidCpf } from 'shared/helpers/patientHelper';

// The patients a contact holds (a mother booking for herself and her son), each saved on its own.
const props = defineProps({
  contactId: { type: Number, required: true },
});

const { t } = useI18n();
const { checkFeatureAccess } = usePolicy();
// Without access to the patient data the name, CPF, birth date and notes arrive masked.
const canViewPii = checkFeatureAccess('contacts.view_pii');

const patients = ref([]);
const savingKey = ref(null);
const confirmingKey = ref(null);
let newKey = 0;

const toForm = patient => ({
  key: patient.id,
  id: patient.id,
  name: patient.name || '',
  cpf: canViewPii ? formatCpf(patient.cpf) : patient.cpf || '',
  birthDate: patient.birth_date || '',
  healthInsurance: patient.health_insurance || '',
  erpPatientId: patient.erp_patient_id || '',
  patientNotes: patient.patient_notes || '',
});

const load = async () => {
  const { data } = await PatientsAPI.forContact(props.contactId);
  patients.value = data.payload.map(toForm);
};

watch(() => props.contactId, load, { immediate: true });

const addPatient = () => {
  newKey += 1;
  patients.value.push({ ...toForm({}), key: `new-${newKey}` });
};

const cpfInvalid = patient => !!patient.cpf && !isValidCpf(patient.cpf);

const errorMessage = error =>
  error.response?.data?.attributes?.includes('cpf')
    ? t('CONTACTS_LAYOUT.PATIENTS.CPF_INVALID')
    : t('CONTACTS_LAYOUT.PATIENTS.ERROR_MESSAGE');

const save = async patient => {
  if (!patient.name.trim() || cpfInvalid(patient)) return;
  const payload = {
    contact_id: props.contactId,
    name: patient.name.trim(),
    cpf: patient.cpf,
    birth_date: patient.birthDate || null,
    health_insurance: patient.healthInsurance,
    erp_patient_id: patient.erpPatientId,
    patient_notes: patient.patientNotes,
  };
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
  <div class="flex flex-col w-full gap-3">
    <div class="flex items-center justify-between w-full gap-2">
      <span class="py-1 text-sm font-medium text-n-slate-12">
        {{ t('CONTACTS_LAYOUT.PATIENTS.TITLE') }}
      </span>
      <Button
        v-if="canViewPii"
        :label="t('CONTACTS_LAYOUT.PATIENTS.ADD')"
        icon="i-lucide-plus"
        size="sm"
        variant="faded"
        color="slate"
        @click="addPatient"
      />
    </div>
    <p v-if="!patients.length" class="mb-0 text-sm text-n-slate-11">
      {{ t('CONTACTS_LAYOUT.PATIENTS.EMPTY') }}
    </p>
    <div
      v-for="patient in patients"
      :key="patient.key"
      class="flex flex-col w-full gap-3 p-3 border rounded-xl border-n-weak"
    >
      <template v-if="canViewPii">
        <div class="grid w-full grid-cols-1 gap-3 sm:grid-cols-2">
          <Input
            v-model="patient.name"
            :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.NAME')"
            class="w-full sm:col-span-2"
          />
          <Input
            :model-value="patient.cpf"
            :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.CPF')"
            :message="
              cpfInvalid(patient)
                ? t('CONTACTS_LAYOUT.PATIENTS.CPF_INVALID')
                : ''
            "
            :message-type="cpfInvalid(patient) ? 'error' : 'info'"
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
            v-model="patient.healthInsurance"
            :label="t('CONTACTS_LAYOUT.PATIENTS.FORM.HEALTH_INSURANCE')"
            class="w-full"
          />
          <Input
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
        <span v-if="patient.erpPatientId">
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
</template>
