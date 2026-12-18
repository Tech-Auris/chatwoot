<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { debounce } from '@chatwoot/utils';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import { useEmitter } from 'dashboard/composables/emitter';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { dynamicTime } from 'shared/helpers/timeHelper';
import { formatCpf, describeBirthDate } from 'shared/helpers/patientHelper';
import PatientsAPI from 'dashboard/api/patients';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';

// Prontuário → Pacientes: every patient of the account, with or without a contact,
// filtered and a page at a time. A row opens the patient (Show.vue).
const PER_PAGE = 25;

const { t, locale } = useI18n();
const router = useRouter();
const { checkFeatureAccess } = usePolicy();
const canViewPii = checkFeatureAccess('contacts.view_pii');
// The ERP id column (and its mention in the search) only for clinics on an external ERP.
const { hasExternalErp } = useErpPlan();

const search = ref('');
const healthInsurance = ref('');
const link = ref('');
const birthdayMonth = ref('');
const sort = ref('name');
const page = ref(1);

const patients = ref([]);
const count = ref(0);
const healthInsurances = ref([]);
const loading = ref(false);
const error = ref(false);

let requestId = 0;
const fetchPatients = async () => {
  requestId += 1;
  const current = requestId;
  loading.value = true;
  error.value = false;
  try {
    const { data } = await PatientsAPI.list({
      q: search.value.trim() || undefined,
      health_insurance: healthInsurance.value || undefined,
      link: link.value || undefined,
      birthday_month: birthdayMonth.value || undefined,
      sort: sort.value,
      page: page.value,
      per_page: PER_PAGE,
    });
    if (current !== requestId) return;
    patients.value = data.payload;
    count.value = data.meta.count;
    healthInsurances.value = data.meta.health_insurances;
  } catch {
    if (current === requestId) error.value = true;
  } finally {
    if (current === requestId) loading.value = false;
  }
};

const refetchFromFirstPage = () => {
  if (page.value === 1) fetchPatients();
  else page.value = 1;
};
const onSearch = debounce(refetchFromFirstPage, 400);

watch(search, onSearch);
watch([healthInsurance, link, birthdayMonth, sort], refetchFromFirstPage);
watch(page, fetchPatients, { immediate: true });
// A patient changed elsewhere (the AI, another member): the current page reloads.
useEmitter(BUS_EVENTS.PATIENT_UPDATED, debounce(fetchPatients, 1000));

const hasFilters = computed(
  () =>
    !!(
      search.value ||
      healthInsurance.value ||
      link.value ||
      birthdayMonth.value
    )
);
const clearFilters = () => {
  search.value = '';
  healthInsurance.value = '';
  link.value = '';
  birthdayMonth.value = '';
};

const healthInsuranceOptions = computed(() => [
  { value: '', label: t('PATIENTS_PAGE.FILTERS.ALL_HEALTH_INSURANCES') },
  ...healthInsurances.value.map(name => ({ value: name, label: name })),
]);
const linkOptions = computed(() => [
  { value: '', label: t('PATIENTS_PAGE.FILTERS.ALL_LINKS') },
  { value: 'linked', label: t('PATIENTS_PAGE.FILTERS.LINKED') },
  { value: 'unlinked', label: t('PATIENTS_PAGE.FILTERS.UNLINKED') },
]);
const monthOptions = computed(() => {
  const formatter = new Intl.DateTimeFormat(locale.value.replace('_', '-'), {
    month: 'long',
  });
  return [
    { value: '', label: t('PATIENTS_PAGE.FILTERS.ANY_BIRTHDAY') },
    ...Array.from({ length: 12 }, (_, index) => ({
      value: String(index + 1),
      label: t('PATIENTS_PAGE.FILTERS.BIRTHDAY_IN', {
        month: formatter.format(new Date(2000, index, 1)),
      }),
    })),
  ];
});
const sortOptions = computed(() => [
  { value: 'name', label: t('PATIENTS_PAGE.FILTERS.SORT_NAME') },
  { value: 'recent', label: t('PATIENTS_PAGE.FILTERS.SORT_RECENT') },
  { value: 'birthday', label: t('PATIENTS_PAGE.FILTERS.SORT_BIRTHDAY') },
]);

const cpfOf = patient => (canViewPii ? formatCpf(patient.cpf) : patient.cpf);
const birthDateOf = patient => {
  const described = canViewPii && describeBirthDate(patient.birth_date);
  return described
    ? t('PATIENTS_PAGE.TABLE.AGE', described)
    : patient.birth_date;
};
const lastActivityOf = patient =>
  patient.contact?.last_activity_at
    ? dynamicTime(patient.contact.last_activity_at)
    : '';

const openPatient = patient =>
  router.push({
    name: 'management_patient_show',
    params: { patientId: patient.id },
  });
const newPatient = () => router.push({ name: 'management_patient_new' });
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-solid-1">
    <div class="px-6 pt-5 pb-4 border-b border-n-weak">
      <div class="flex items-start justify-between gap-4">
        <div>
          <h1 class="m-0 text-2xl font-semibold leading-tight text-n-slate-12">
            {{ t('PATIENTS_PAGE.TITLE') }}
          </h1>
          <p class="mt-1 mb-0 text-sm text-n-slate-11">
            {{ t('PATIENTS_PAGE.SUBTITLE') }}
          </p>
        </div>
        <Button
          v-if="canViewPii"
          :label="t('PATIENTS_PAGE.NEW')"
          icon="i-lucide-plus"
          size="sm"
          @click="newPatient"
        />
      </div>
      <div class="flex flex-wrap items-center gap-2 mt-4">
        <Input
          v-model="search"
          :placeholder="
            hasExternalErp
              ? t('PATIENTS_PAGE.FILTERS.SEARCH_WITH_ERP')
              : t('PATIENTS_PAGE.FILTERS.SEARCH')
          "
          class="w-full sm:w-96"
        />
        <Select v-model="healthInsurance" :options="healthInsuranceOptions" />
        <Select v-model="link" :options="linkOptions" />
        <Select
          v-if="canViewPii"
          v-model="birthdayMonth"
          :options="monthOptions"
        />
        <Select v-model="sort" :options="sortOptions" />
        <Button
          v-if="hasFilters"
          :label="t('PATIENTS_PAGE.FILTERS.CLEAR')"
          size="sm"
          variant="ghost"
          color="slate"
          @click="clearFilters"
        />
        <span class="ml-auto text-sm text-n-slate-11">
          {{ t('PATIENTS_PAGE.COUNT', { count }, count) }}
        </span>
      </div>
    </div>

    <div class="flex-1 overflow-auto">
      <div
        v-if="loading && !patients.length"
        class="flex justify-center py-10 text-n-slate-11"
      >
        <Spinner />
      </div>
      <p v-else-if="error" class="py-10 text-sm text-center text-n-ruby-11">
        {{ t('PATIENTS_PAGE.ERROR') }}
      </p>
      <p
        v-else-if="!patients.length"
        class="py-10 text-sm text-center text-n-slate-11"
      >
        {{ t('PATIENTS_PAGE.EMPTY') }}
      </p>
      <table
        v-else
        class="w-full text-sm text-left border-collapse"
        :class="{ 'opacity-60': loading }"
      >
        <thead class="sticky top-0 bg-n-solid-2">
          <tr class="text-xs uppercase text-n-slate-11">
            <th class="px-6 py-2 font-medium">
              {{ t('PATIENTS_PAGE.TABLE.PATIENT') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ t('PATIENTS_PAGE.TABLE.CPF') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ t('PATIENTS_PAGE.TABLE.BIRTH_DATE') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ t('PATIENTS_PAGE.TABLE.HEALTH_INSURANCE') }}
            </th>
            <th v-if="hasExternalErp" class="px-3 py-2 font-medium">
              {{ t('PATIENTS_PAGE.TABLE.ERP_PATIENT_ID') }}
            </th>
            <th class="px-3 py-2 font-medium">
              {{ t('PATIENTS_PAGE.TABLE.CONTACT') }}
            </th>
            <th class="px-6 py-2 font-medium">
              {{ t('PATIENTS_PAGE.TABLE.LAST_ACTIVITY') }}
            </th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="patient in patients"
            :key="patient.id"
            class="border-t cursor-pointer border-n-weak hover:bg-n-alpha-1"
            @click="openPatient(patient)"
          >
            <td class="px-6 py-3">
              <div class="font-medium text-n-slate-12">
                {{ patient.display_name }}
              </div>
              <div class="text-xs text-n-slate-11">
                {{ patient.phone_number || patient['e-mail'] }}
              </div>
            </td>
            <td class="px-3 py-3 text-n-slate-12">{{ cpfOf(patient) }}</td>
            <td class="px-3 py-3 text-n-slate-12">
              {{ birthDateOf(patient) }}
            </td>
            <td class="px-3 py-3 text-n-slate-12">
              {{ patient.health_insurance }}
            </td>
            <td v-if="hasExternalErp" class="px-3 py-3 text-n-slate-12">
              {{ patient.patient_id_ERP }}
            </td>
            <td class="px-3 py-3">
              <div v-if="patient.contact" class="flex items-center gap-2">
                <Avatar
                  :src="patient.contact.thumbnail"
                  :name="patient.contact.name"
                  :size="20"
                  rounded-full
                />
                <span class="truncate text-n-slate-12">
                  {{ patient.contact.name }}
                </span>
              </div>
              <span v-else class="text-n-slate-10">
                {{ t('PATIENTS_PAGE.TABLE.NO_CONTACT') }}
              </span>
            </td>
            <td class="px-6 py-3 text-n-slate-11">
              {{ lastActivityOf(patient) }}
            </td>
          </tr>
        </tbody>
      </table>
    </div>

    <div v-if="count > PER_PAGE" class="px-6 py-3 border-t border-n-weak">
      <PaginationFooter
        v-model:current-page="page"
        :total-items="count"
        :items-per-page="PER_PAGE"
      />
    </div>
  </div>
</template>
