<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useAccount } from 'dashboard/composables/useAccount';
import { formatCpf, describeBirthDate } from 'shared/helpers/patientHelper';
import ProfessionalPortalAPI from 'dashboard/api/professionalPortal';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ClinicalRecordsPanel from 'dashboard/components-next/prontuario/ClinicalRecordsPanel.vue';
import { zonedParts } from '../agenda/agendaTime';

// One patient of the professional login: the registration data and alerts
// (read only), the appointments with this professional and the electronic
// medical record. Opened from Minha agenda, `?appointment_id=` ties the new
// entries to that appointment.
const { t } = useI18n();
const route = useRoute();
const { accountScopedRoute } = useAccount();

const patient = ref(null);
const error = ref(false);

const fetchPatient = async () => {
  error.value = false;
  try {
    const { data } = await ProfessionalPortalAPI.show(route.params.patientId);
    patient.value = data.payload;
  } catch {
    error.value = true;
  }
};
watch(() => route.params.patientId, fetchPatient, { immediate: true });

const fields = computed(() => {
  if (!patient.value) return [];
  const birth = describeBirthDate(patient.value.birth_date);
  return [
    ['FULL_NAME', patient.value.full_name],
    ['SOCIAL_NAME', patient.value.social_name],
    ['CPF', patient.value.cpf && formatCpf(patient.value.cpf)],
    [
      'BIRTH_DATE',
      birth &&
        `${birth.date} · ${t('PROFESSIONAL_PORTAL.PATIENTS.FIELDS.AGE', { age: birth.age })}`,
    ],
    ['PHONE', patient.value.phone_number],
    ['EMAIL', patient.value.email],
    ['HEALTH_INSURANCE', patient.value.health_insurance],
  ].filter(([, value]) => value);
});

const whenOf = iso => {
  const { date, time } = zonedParts(iso);
  const [year, month, day] = date.split('-');
  return `${day}/${month}/${year} ${time}`;
};
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-y-auto bg-n-solid-1">
    <div class="px-6 pt-5 pb-4 border-b border-n-weak">
      <router-link
        :to="accountScopedRoute('professional_my_patients')"
        class="flex items-center gap-1 mb-2 text-sm text-n-slate-11 hover:underline"
      >
        <span class="i-lucide-chevron-left size-4" />
        {{ t('PROFESSIONAL_PORTAL.PATIENTS.BACK') }}
      </router-link>
      <h1 class="m-0 text-2xl font-semibold text-n-slate-12">
        {{ patient?.display_name }}
      </h1>
      <p
        v-if="patient?.alerts"
        class="flex items-center gap-2 px-3 py-2 mt-2 mb-0 text-sm rounded-lg bg-n-ruby-3 text-n-ruby-11"
      >
        <span class="i-lucide-triangle-alert size-4 shrink-0" />
        {{ patient.alerts }}
      </p>
    </div>
    <p v-if="error" class="px-6 py-4 text-sm text-n-ruby-11">
      {{ t('PROFESSIONAL_PORTAL.PATIENTS.ERROR') }}
    </p>
    <Spinner v-else-if="!patient" class="self-center my-6" />
    <div v-else class="grid grid-cols-1 gap-6 px-6 py-4 md:grid-cols-2">
      <section class="flex flex-col gap-3">
        <h2 class="m-0 text-sm font-medium text-n-slate-12">
          {{ t('PROFESSIONAL_PORTAL.PATIENTS.DATA') }}
        </h2>
        <dl class="grid grid-cols-[10rem_1fr] gap-x-3 gap-y-2 m-0 text-sm">
          <template v-for="[key, value] in fields" :key="key">
            <dt class="text-n-slate-11">
              {{ t(`PROFESSIONAL_PORTAL.PATIENTS.FIELDS.${key}`) }}
            </dt>
            <dd class="m-0 text-n-slate-12">{{ value }}</dd>
          </template>
        </dl>
      </section>
      <section class="flex flex-col gap-3">
        <h2 class="m-0 text-sm font-medium text-n-slate-12">
          {{ t('PROFESSIONAL_PORTAL.PATIENTS.HISTORY') }}
        </h2>
        <p
          v-if="!patient.appointments.length"
          class="m-0 text-sm text-n-slate-11"
        >
          {{ t('PROFESSIONAL_PORTAL.PATIENTS.NO_HISTORY') }}
        </p>
        <div
          v-for="appointment in patient.appointments"
          :key="appointment.id"
          class="flex flex-wrap items-center justify-between gap-2 px-3 py-2 text-sm rounded-lg outline outline-1 outline-n-weak"
        >
          <div class="flex flex-col">
            <span class="text-n-slate-12">
              {{ whenOf(appointment.starts_at) }}
            </span>
            <span class="text-xs text-n-slate-11">
              {{
                [appointment.procedure_name, appointment.clinic_unit_name]
                  .filter(Boolean)
                  .join(' · ')
              }}
            </span>
          </div>
          <span class="text-xs text-n-slate-11">
            {{ t(`AGENDA.STATUS.${appointment.status.toUpperCase()}`) }}
          </span>
        </div>
      </section>
      <ClinicalRecordsPanel
        class="md:col-span-2"
        :patient-id="patient.id"
        :appointment-id="route.query.appointment_id"
      />
    </div>
  </div>
</template>
