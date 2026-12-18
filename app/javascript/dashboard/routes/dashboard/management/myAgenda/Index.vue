<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { addDays, format, parseISO } from 'date-fns';
import { useAlert } from 'dashboard/composables';
import { useAccount } from 'dashboard/composables/useAccount';
import ProfessionalPortalAPI from 'dashboard/api/professionalPortal';
import NativeAgendaAPI from 'dashboard/api/nativeAgenda';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import ScheduleBlockDialog from '../agenda/components/ScheduleBlockDialog.vue';
import { zonedParts } from '../agenda/agendaTime';

// Minha agenda (professional login): one day of the professional's own
// appointments with the day's summary. They confirm, mark as attended or
// no-show and block their own time; the reception books, reschedules and cancels.
const { t } = useI18n();
const { accountScopedRoute } = useAccount();

const toInputDate = date => format(date, 'yyyy-MM-dd');
const date = ref(toInputDate(new Date()));
const agenda = ref(null);
const loading = ref(false);
const error = ref(false);
const acting = ref(null);
const blockDialog = ref(null);

const fetchAgenda = async () => {
  loading.value = true;
  error.value = false;
  try {
    const { data } = await ProfessionalPortalAPI.agenda(date.value);
    agenda.value = data;
  } catch {
    error.value = true;
  } finally {
    loading.value = false;
  }
};
watch(date, fetchAgenda, { immediate: true });

const shiftDate = days => {
  date.value = toInputDate(addDays(parseISO(date.value), days));
};

const SUMMARY = ['scheduled', 'confirmed', 'attended', 'waiting'];
const units = computed(() => agenda.value?.professional?.units || []);
const appointments = computed(() => agenda.value?.appointments || []);
const blocks = computed(() => agenda.value?.blocks || []);

const timeOf = iso => (iso ? zonedParts(iso).time : '');
const isOpen = appointment =>
  ['scheduled', 'rescheduled', 'confirmed'].includes(appointment.status);
const actionsFor = appointment => {
  if (!appointment.editable || !isOpen(appointment)) return [];
  return appointment.status === 'confirmed'
    ? ['attend', 'no_show']
    : ['confirm', 'attend', 'no_show'];
};

const act = async (appointment, action) => {
  acting.value = `${appointment.id}-${action}`;
  try {
    await NativeAgendaAPI.act(appointment.id, action);
    await fetchAgenda();
  } catch (e) {
    useAlert(
      e.response?.data?.error || t('PROFESSIONAL_PORTAL.AGENDA.ACTION_ERROR')
    );
  } finally {
    acting.value = null;
  }
};

const unblock = async block => {
  try {
    await NativeAgendaAPI.deleteBlock(block.id);
    await fetchAgenda();
  } catch (e) {
    useAlert(
      e.response?.data?.error || t('PROFESSIONAL_PORTAL.AGENDA.ACTION_ERROR')
    );
  }
};

const STATUS_CLASS = {
  scheduled: 'bg-n-alpha-2 text-n-slate-11',
  rescheduled: 'bg-n-alpha-2 text-n-slate-11',
  confirmed: 'bg-n-blue-3 text-n-blue-11',
  attended: 'bg-n-teal-3 text-n-teal-11',
  no_show: 'bg-n-ruby-3 text-n-ruby-11',
  canceled: 'bg-n-alpha-2 text-n-slate-10 line-through',
};
const ACTION_LABEL = {
  confirm: 'AGENDA.ACTIONS.CONFIRM',
  attend: 'AGENDA.ACTIONS.ATTEND',
  no_show: 'AGENDA.ACTIONS.NO_SHOW',
};

const CONTROL_CLASS =
  '!mb-0 !w-auto !h-8 !py-0 bg-n-alpha-black2 outline outline-1 outline-n-weak rounded-lg px-3 text-sm text-n-slate-12 focus:outline-n-brand';
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-y-auto bg-n-solid-1">
    <div class="px-6 pt-5 pb-4 border-b border-n-weak">
      <div class="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1 class="m-0 text-2xl font-semibold text-n-slate-12">
            {{ t('PROFESSIONAL_PORTAL.AGENDA.TITLE') }}
          </h1>
          <p class="mt-1 mb-4 text-sm text-n-slate-11">
            {{ t('PROFESSIONAL_PORTAL.AGENDA.SUBTITLE') }}
          </p>
        </div>
        <Button
          v-if="units.length"
          :label="t('AGENDA.BLOCK_TIME')"
          icon="i-lucide-ban"
          variant="outline"
          color="slate"
          size="sm"
          @click="blockDialog.open({ date })"
        />
      </div>
      <div class="flex flex-wrap items-center gap-1">
        <Button
          icon="i-lucide-chevron-left"
          variant="ghost"
          color="slate"
          size="sm"
          :aria-label="t('AGENDA.PREVIOUS')"
          @click="shiftDate(-1)"
        />
        <Button
          :label="t('AGENDA.TODAY')"
          variant="outline"
          color="slate"
          size="sm"
          @click="date = toInputDate(new Date())"
        />
        <Button
          icon="i-lucide-chevron-right"
          variant="ghost"
          color="slate"
          size="sm"
          :aria-label="t('AGENDA.NEXT')"
          @click="shiftDate(1)"
        />
        <input
          v-model="date"
          type="date"
          :aria-label="t('AGENDA.DATE')"
          :class="CONTROL_CLASS"
        />
      </div>
    </div>

    <div class="flex flex-col gap-4 px-6 py-4">
      <div class="grid grid-cols-2 gap-3 md:grid-cols-4">
        <div
          v-for="key in SUMMARY"
          :key="key"
          class="flex flex-col gap-1 p-3 rounded-xl outline outline-1 outline-n-weak"
        >
          <span class="text-xs text-n-slate-11">
            {{ t(`PROFESSIONAL_PORTAL.AGENDA.SUMMARY.${key.toUpperCase()}`) }}
          </span>
          <span class="text-2xl font-semibold text-n-slate-12">
            {{ agenda?.summary?.[key] ?? 0 }}
          </span>
        </div>
      </div>

      <Spinner v-if="loading && !agenda" class="self-center" />
      <p v-else-if="error" class="text-sm text-n-ruby-11">
        {{ t('PROFESSIONAL_PORTAL.AGENDA.ERROR') }}
      </p>
      <p v-else-if="!appointments.length" class="text-sm text-n-slate-11">
        {{ t('PROFESSIONAL_PORTAL.AGENDA.EMPTY') }}
      </p>
      <ul v-else class="flex flex-col gap-2 p-0 m-0 list-none">
        <li
          v-for="appointment in appointments"
          :key="appointment.id"
          class="flex flex-wrap items-center gap-3 px-3 py-2 rounded-lg outline outline-1 outline-n-weak"
        >
          <span class="w-28 text-sm font-medium text-n-slate-12">
            {{ timeOf(appointment.starts_at) }} –
            {{ timeOf(appointment.ends_at) }}
          </span>
          <div class="flex flex-col flex-grow min-w-0">
            <router-link
              v-if="appointment.patient_id"
              :to="
                accountScopedRoute(
                  'professional_my_patient_show',
                  { patientId: appointment.patient_id },
                  { appointment_id: appointment.id }
                )
              "
              class="text-sm text-n-slate-12 hover:underline"
            >
              {{ appointment.patient_name }}
            </router-link>
            <span v-else class="text-sm text-n-slate-12">
              {{ appointment.patient_name }}
            </span>
            <span class="text-xs text-n-slate-11">
              {{
                [appointment.procedure_name, appointment.clinic_unit_name]
                  .filter(Boolean)
                  .join(' · ')
              }}
            </span>
          </div>
          <span
            v-if="appointment.arrived_at && isOpen(appointment)"
            class="px-2 text-xs font-medium leading-5 rounded bg-n-amber-3 text-n-amber-11"
          >
            {{
              t('PROFESSIONAL_PORTAL.AGENDA.ARRIVED_AT', {
                time: timeOf(appointment.arrived_at),
              })
            }}
          </span>
          <span
            class="px-2 text-xs font-medium leading-5 rounded"
            :class="STATUS_CLASS[appointment.status]"
          >
            {{ t(`AGENDA.STATUS.${appointment.status.toUpperCase()}`) }}
          </span>
          <div class="flex gap-1">
            <Button
              v-for="action in actionsFor(appointment)"
              :key="action"
              :label="t(ACTION_LABEL[action])"
              :is-loading="acting === `${appointment.id}-${action}`"
              variant="faded"
              :color="action === 'no_show' ? 'ruby' : 'blue'"
              size="xs"
              @click="act(appointment, action)"
            />
          </div>
        </li>
      </ul>

      <div v-if="blocks.length" class="flex flex-col gap-2">
        <h2 class="m-0 text-sm font-medium text-n-slate-12">
          {{ t('PROFESSIONAL_PORTAL.AGENDA.BLOCKS') }}
        </h2>
        <div
          v-for="block in blocks"
          :key="block.id"
          class="flex flex-wrap items-center gap-3 px-3 py-2 text-sm rounded-lg bg-n-alpha-1 text-n-slate-11"
        >
          <span class="w-28">
            {{ timeOf(block.starts_at) }} – {{ timeOf(block.ends_at) }}
          </span>
          <span class="flex-grow">
            {{
              [
                block.reason,
                block.own ? null : t('PROFESSIONAL_PORTAL.AGENDA.UNIT_BLOCK'),
                block.clinic_unit_name,
              ]
                .filter(Boolean)
                .join(' · ')
            }}
          </span>
          <Button
            v-if="block.own"
            :label="t('PROFESSIONAL_PORTAL.AGENDA.UNBLOCK')"
            variant="ghost"
            color="slate"
            size="xs"
            @click="unblock(block)"
          />
        </div>
      </div>
    </div>

    <ScheduleBlockDialog
      ref="blockDialog"
      :units="units"
      own-time
      @saved="fetchAgenda"
    />
  </div>
</template>
