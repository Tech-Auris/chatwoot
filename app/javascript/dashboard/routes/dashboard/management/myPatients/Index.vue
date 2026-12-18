<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { debounce } from '@chatwoot/utils';
import { useAccount } from 'dashboard/composables/useAccount';
import ProfessionalPortalAPI from 'dashboard/api/professionalPortal';
import Input from 'dashboard/components-next/input/Input.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import { zonedParts } from '../agenda/agendaTime';

// Meus pacientes (professional login): the patients with at least one
// appointment with the professional (or all of them, when the clinic lets them
// read every medical record), a page at a time. A row opens the patient.
const PER_PAGE = 25;

const { t } = useI18n();
const { accountScopedRoute } = useAccount();

const search = ref('');
const page = ref(1);
const patients = ref([]);
const count = ref(0);
const loading = ref(false);
const error = ref(false);

const fetchPatients = async () => {
  loading.value = true;
  error.value = false;
  try {
    const { data } = await ProfessionalPortalAPI.patients({
      q: search.value || undefined,
      page: page.value,
    });
    patients.value = data.payload;
    count.value = data.meta.count;
  } catch {
    error.value = true;
  } finally {
    loading.value = false;
  }
};

watch(page, fetchPatients, { immediate: true });
watch(
  search,
  debounce(() => {
    if (page.value === 1) fetchPatients();
    else page.value = 1;
  }, 300)
);

const dateOf = iso => {
  if (!iso) return '';
  const [year, month, day] = zonedParts(iso).date.split('-');
  return `${day}/${month}/${year}`;
};
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-y-auto bg-n-solid-1">
    <div class="px-6 pt-5 pb-4 border-b border-n-weak">
      <h1 class="m-0 text-2xl font-semibold text-n-slate-12">
        {{ t('PROFESSIONAL_PORTAL.PATIENTS.TITLE') }}
      </h1>
      <p class="mt-1 mb-4 text-sm text-n-slate-11">
        {{ t('PROFESSIONAL_PORTAL.PATIENTS.SUBTITLE') }}
      </p>
      <Input
        v-model="search"
        class="max-w-sm"
        :placeholder="t('PROFESSIONAL_PORTAL.PATIENTS.SEARCH')"
      />
    </div>
    <div class="flex flex-col gap-2 px-6 py-4">
      <Spinner v-if="loading && !patients.length" class="self-center" />
      <p v-else-if="error" class="text-sm text-n-ruby-11">
        {{ t('PROFESSIONAL_PORTAL.PATIENTS.ERROR') }}
      </p>
      <p v-else-if="!patients.length" class="text-sm text-n-slate-11">
        {{ t('PROFESSIONAL_PORTAL.PATIENTS.EMPTY') }}
      </p>
      <router-link
        v-for="patient in patients"
        :key="patient.id"
        :to="
          accountScopedRoute('professional_my_patient_show', {
            patientId: patient.id,
          })
        "
        class="flex flex-wrap items-center justify-between gap-2 px-3 py-2 rounded-lg outline outline-1 outline-n-weak hover:bg-n-alpha-1"
      >
        <span class="text-sm text-n-slate-12">{{ patient.display_name }}</span>
        <span
          v-if="patient.last_appointment_at"
          class="text-xs text-n-slate-11"
        >
          {{
            t('PROFESSIONAL_PORTAL.PATIENTS.LAST_APPOINTMENT', {
              date: dateOf(patient.last_appointment_at),
            })
          }}
        </span>
      </router-link>
    </div>
    <PaginationFooter
      v-if="count > PER_PAGE"
      v-model:current-page="page"
      :total-items="count"
      :items-per-page="PER_PAGE"
    />
  </div>
</template>
