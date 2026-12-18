<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { debounce } from '@chatwoot/utils';
import { useAlert } from 'dashboard/composables';
import ReceivablesAPI from 'dashboard/api/receivables';
import PatientsAPI from 'dashboard/api/patients';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import { parseReaisToCents } from 'shared/helpers/currencyHelper';

// "+ Nova cobrança": a charge typed by hand (a product sale, a one-off charge)
// for a patient or an insurer of the unit, in monthly installments.
const props = defineProps({
  units: { type: Array, required: true },
});

const emit = defineEmits(['created']);
const { t } = useI18n();

const SELECT_CLASS = '!w-full [&>select]:w-full';

const dialog = ref(null);
const saving = ref(false);
const form = ref({});
const insurers = ref([]);
const patient = ref(null);
const patientQuery = ref('');
const patientResults = ref([]);

const open = () => {
  form.value = {
    clinic_unit_id: props.units.length === 1 ? props.units[0].id : '',
    payer_kind: 'patient',
    clinic_insurer_id: '',
    description: '',
    total: '',
    installments_count: 1,
    first_due_on: new Date().toISOString().slice(0, 10),
  };
  patient.value = null;
  patientQuery.value = '';
  dialog.value.open();
};

defineExpose({ open });

const unitOptions = computed(() =>
  props.units.map(unit => ({ value: unit.id, label: unit.name }))
);
const payerKindOptions = computed(() =>
  ['patient', 'insurer'].map(kind => ({
    value: kind,
    label: t(`FINANCIAL.PAYER_KIND.${kind}`),
  }))
);
const insurerOptions = computed(() =>
  insurers.value.map(item => ({ value: item.id, label: item.name }))
);

watch(
  () => form.value.clinic_unit_id,
  async unitId => {
    insurers.value = [];
    if (!unitId) return;
    const { data } = await ClinicUnitRecordsAPI.list(unitId, 'insurers');
    insurers.value = data.payload.filter(item => item.active !== false);
  }
);

watch(
  patientQuery,
  debounce(async () => {
    const query = patientQuery.value.trim();
    if (query.length < 2) {
      patientResults.value = [];
      return;
    }
    const { data } = await PatientsAPI.list({ q: query, per_page: 8 });
    patientResults.value = data.payload;
  }, 300)
);

const choosePatient = item => {
  patient.value = item;
  patientResults.value = [];
  patientQuery.value = '';
};

const canSave = computed(
  () =>
    form.value.clinic_unit_id &&
    parseReaisToCents(form.value.total) > 0 &&
    (form.value.payer_kind === 'patient'
      ? patient.value
      : form.value.clinic_insurer_id)
);

const save = async () => {
  saving.value = true;
  try {
    await ReceivablesAPI.create({
      clinic_unit_id: form.value.clinic_unit_id,
      payer_kind: form.value.payer_kind,
      patient_id: patient.value?.id,
      clinic_insurer_id: form.value.clinic_insurer_id || undefined,
      description: form.value.description,
      total_cents: parseReaisToCents(form.value.total),
      installments_count: form.value.installments_count,
      first_due_on: form.value.first_due_on,
    });
    useAlert(t('FINANCIAL.FORM.SAVED'));
    dialog.value.close();
    emit('created');
  } catch (e) {
    useAlert(e?.response?.data?.error || t('FINANCIAL.FORM.ERROR'));
  } finally {
    saving.value = false;
  }
};
</script>

<template>
  <Dialog
    ref="dialog"
    :title="t('FINANCIAL.FORM.TITLE')"
    :confirm-button-label="t('FINANCIAL.FORM.SAVE')"
    :disable-confirm-button="!canSave"
    :is-loading="saving"
    width="lg"
    overflow-y-auto
    @confirm="save"
  >
    <div class="flex flex-col gap-3">
      <label class="flex flex-col gap-1 text-sm text-n-slate-12">
        {{ t('FINANCIAL.FORM.UNIT') }}
        <Select
          v-model="form.clinic_unit_id"
          :options="unitOptions"
          :class="SELECT_CLASS"
        />
      </label>
      <label class="flex flex-col gap-1 text-sm text-n-slate-12">
        {{ t('FINANCIAL.FORM.PAYER_KIND') }}
        <Select
          v-model="form.payer_kind"
          :options="payerKindOptions"
          :class="SELECT_CLASS"
        />
      </label>
      <div
        v-if="form.payer_kind === 'patient'"
        class="flex flex-col gap-1 text-sm text-n-slate-12"
      >
        {{ t('FINANCIAL.FORM.PATIENT') }}
        <span v-if="patient" class="font-medium">
          {{ patient.display_name }}
        </span>
        <Input
          v-model="patientQuery"
          :placeholder="t('FINANCIAL.FORM.PATIENT_SEARCH')"
        />
        <button
          v-for="item in patientResults"
          :key="item.id"
          type="button"
          class="px-2 py-1.5 text-left rounded-lg hover:bg-n-alpha-1"
          @click="choosePatient(item)"
        >
          {{ item.display_name }}
        </button>
      </div>
      <label v-else class="flex flex-col gap-1 text-sm text-n-slate-12">
        {{ t('FINANCIAL.FORM.INSURER') }}
        <Select
          v-model="form.clinic_insurer_id"
          :options="insurerOptions"
          :class="SELECT_CLASS"
        />
      </label>
      <Input
        v-model="form.description"
        :label="t('FINANCIAL.FORM.DESCRIPTION')"
      />
      <div class="grid grid-cols-3 gap-3">
        <Input v-model="form.total" :label="t('FINANCIAL.FORM.TOTAL')" />
        <Input
          v-model="form.installments_count"
          type="number"
          :label="t('FINANCIAL.FORM.INSTALLMENTS')"
        />
        <Input
          v-model="form.first_due_on"
          type="date"
          :label="t('FINANCIAL.FORM.FIRST_DUE')"
        />
      </div>
    </div>
  </Dialog>
</template>
