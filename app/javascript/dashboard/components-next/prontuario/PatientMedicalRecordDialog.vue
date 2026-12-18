<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { format } from 'date-fns';
import MedicalRecordsAPI from 'dashboard/api/medicalRecords';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';

// One patient's electronic medical record from Prontuário → Pacientes (Padrão plan): the
// finalized entries, by whom and when, as in Prontuário eletrônico. The clinical content
// stays with the professional logins (ClinicalRecordsController), so it is not shown here.
const props = defineProps({
  patientId: { type: [Number, String], required: true },
  recordNumber: { type: [Number, String], default: null },
});

const PER_PAGE = 25;
const { t } = useI18n();
const dialogRef = ref(null);
const records = ref([]);
const count = ref(0);
const page = ref(1);
const loading = ref(false);
const error = ref(false);

const fetchRecords = async () => {
  loading.value = true;
  error.value = false;
  try {
    const { data } = await MedicalRecordsAPI.list({
      patient_id: props.patientId,
      page: page.value,
    });
    records.value = data.payload;
    count.value = data.meta.count;
  } catch {
    error.value = true;
  } finally {
    loading.value = false;
  }
};
watch(page, fetchRecords);

const open = () => {
  records.value = [];
  if (page.value === 1) fetchRecords();
  else page.value = 1;
  dialogRef.value.open();
};

const when = iso => format(new Date(iso), 'dd/MM/yyyy HH:mm');

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    type="alert"
    :title="
      recordNumber
        ? t('CLINICAL_RECORD.PATIENT_DIALOG.TITLE_NUMBER', {
            number: recordNumber,
          })
        : t('CLINICAL_RECORD.RECEPTION.TITLE')
    "
    :description="t('CLINICAL_RECORD.PATIENT_DIALOG.DESCRIPTION')"
    :cancel-button-label="t('CLINICAL_RECORD.PATIENT_DIALOG.CLOSE')"
    :show-confirm-button="false"
    width="md"
  >
    <div class="flex flex-col gap-2">
      <Spinner v-if="loading && !records.length" class="self-center my-4" />
      <p v-else-if="error" class="m-0 text-sm text-n-ruby-11">
        {{ t('CLINICAL_RECORD.RECEPTION.ERROR') }}
      </p>
      <p v-else-if="!records.length" class="m-0 text-sm text-n-slate-11">
        {{ t('CLINICAL_RECORD.PATIENT_DIALOG.EMPTY') }}
      </p>
      <ol v-else class="flex flex-col gap-2 p-0 m-0 list-none">
        <li
          v-for="record in records"
          :key="record.id"
          class="flex items-center gap-2 px-3 py-2 text-sm rounded-lg outline outline-1 outline-n-weak"
        >
          <span class="i-lucide-file-check size-4 shrink-0 text-n-slate-11" />
          <span class="text-n-slate-12">
            {{
              t('CLINICAL_RECORD.RECEPTION.ROW', {
                professional: record.professional_name,
                date: when(record.finalized_at),
              })
            }}
          </span>
        </li>
      </ol>
      <PaginationFooter
        v-if="count > PER_PAGE"
        v-model:current-page="page"
        :total-items="count"
        :items-per-page="PER_PAGE"
      />
    </div>
  </Dialog>
</template>
