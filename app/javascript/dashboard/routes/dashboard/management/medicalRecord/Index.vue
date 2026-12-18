<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { format } from 'date-fns';
import { debounce } from '@chatwoot/utils';
import { useAccount } from 'dashboard/composables/useAccount';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import MedicalRecordsAPI from 'dashboard/api/medicalRecords';
import Input from 'dashboard/components-next/input/Input.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import LockedFeaturePreview from 'dashboard/components-next/prontuario/LockedFeaturePreview.vue';

// Prontuário eletrônico for the reception, managers and administrators. On the
// Padrão plan: which patients have finalized entries, by whom and when; the
// clinical content is for the professionals only. On Free: the sample with the
// upgrade invite.
const PER_PAGE = 25;

const { t } = useI18n();
const { accountScopedRoute } = useAccount();
const { isFree } = useErpPlan();

const search = ref('');
const page = ref(1);
const records = ref([]);
const count = ref(0);
const loading = ref(false);
const error = ref(false);

const fetchRecords = async () => {
  if (isFree.value) return;
  loading.value = true;
  error.value = false;
  try {
    const { data } = await MedicalRecordsAPI.list({
      q: search.value || undefined,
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

watch(page, fetchRecords, { immediate: true });
watch(
  search,
  debounce(() => {
    if (page.value === 1) fetchRecords();
    else page.value = 1;
  }, 300)
);

const when = iso => format(new Date(iso), 'dd/MM/yyyy HH:mm');
</script>

<template>
  <LockedFeaturePreview v-if="isFree" screen="medical_record" />
  <div v-else class="flex flex-col w-full h-full overflow-y-auto bg-n-solid-1">
    <div class="px-6 pt-5 pb-4 border-b border-n-weak">
      <h1 class="m-0 text-2xl font-semibold text-n-slate-12">
        {{ t('CLINICAL_RECORD.RECEPTION.TITLE') }}
      </h1>
      <p class="mt-1 mb-4 text-sm text-n-slate-11">
        {{ t('CLINICAL_RECORD.RECEPTION.SUBTITLE') }}
      </p>
      <Input
        v-model="search"
        class="max-w-sm"
        :placeholder="t('CLINICAL_RECORD.RECEPTION.SEARCH')"
      />
    </div>
    <div class="flex flex-col gap-2 px-6 py-4">
      <Spinner v-if="loading && !records.length" class="self-center" />
      <p v-else-if="error" class="text-sm text-n-ruby-11">
        {{ t('CLINICAL_RECORD.RECEPTION.ERROR') }}
      </p>
      <p v-else-if="!records.length" class="text-sm text-n-slate-11">
        {{ t('CLINICAL_RECORD.RECEPTION.EMPTY') }}
      </p>
      <div
        v-for="record in records"
        :key="record.id"
        class="flex flex-wrap items-center justify-between gap-2 px-3 py-2 rounded-lg outline outline-1 outline-n-weak"
      >
        <router-link
          :to="
            accountScopedRoute('management_patient_show', {
              patientId: record.patient.id,
            })
          "
          class="text-sm text-n-slate-12 hover:underline"
        >
          {{ record.patient.display_name }}
          <span
            v-if="record.patient.record_number"
            class="text-xs text-n-slate-11"
          >
            ·
            {{
              t('CLINICAL_RECORD.RECEPTION.RECORD_NUMBER', {
                number: record.patient.record_number,
              })
            }}
          </span>
        </router-link>
        <span class="text-xs text-n-slate-11">
          {{
            t('CLINICAL_RECORD.RECEPTION.ROW', {
              professional: record.professional_name,
              date: when(record.finalized_at),
            })
          }}
        </span>
      </div>
    </div>
    <PaginationFooter
      v-if="count > PER_PAGE"
      v-model:current-page="page"
      :total-items="count"
      :items-per-page="PER_PAGE"
    />
  </div>
</template>
