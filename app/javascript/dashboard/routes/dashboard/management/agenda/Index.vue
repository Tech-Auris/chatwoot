<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  addDays,
  format,
  isBefore,
  isSameDay,
  isToday,
  parseISO,
  startOfToday,
  startOfWeek,
} from 'date-fns';
import { useAccount } from 'dashboard/composables/useAccount';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import AgendaAPI from 'dashboard/api/agenda';
import NativeAgendaAPI from 'dashboard/api/nativeAgenda';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import AgendaGrid from './components/AgendaGrid.vue';
import AppointmentDialog from './components/AppointmentDialog.vue';
import AppointmentFormDialog from './components/AppointmentFormDialog.vue';
import ScheduleBlockDialog from './components/ScheduleBlockDialog.vue';
import UpgradeInviteDialog from 'dashboard/components-next/prontuario/UpgradeInviteDialog.vue';
import { blockSpan, bookedByAuris } from './agendaLayout';
import { timeOfMinutes } from './agendaTime';

// Prontuário → Agenda: the clinic's agenda read live from its ERP or calendar (or,
// without one, the appointments the AI booked), by day (a column per professional)
// or by week (a column per day). On the Free plan it is read only: the buttons to
// change it carry a padlock and open the invite to the Prontuário Auris. On the
// Padrão plan the Agenda books (button or click on a free spot), blocks times,
// filters by unit and runs the actions of its own appointments.
const { t } = useI18n();
const { currentAccount } = useAccount();
const { isFree, isPadrao } = useErpPlan();
const upgradeInvite = ref(null);
const openInvite = screen => upgradeInvite.value.open(screen);

const toInputDate = date => format(date, 'yyyy-MM-dd');

const view = ref('day');
const date = ref(toInputDate(new Date()));
const professionalId = ref('');
const unitId = ref('');

const professionals = ref([]);
const appointments = ref([]);
const units = ref([]);
const blocks = ref([]);
const loading = ref(false);
const error = ref(null);

const locale = computed(() =>
  (currentAccount.value?.locale || 'en').replace('_', '-')
);
const selectedDate = computed(() => parseISO(date.value));
const weekDays = computed(() => {
  const monday = startOfWeek(selectedDate.value, { weekStartsOn: 1 });
  return Array.from({ length: 7 }, (_, i) => addDays(monday, i));
});
const period = computed(() =>
  view.value === 'day'
    ? { from: date.value, to: date.value }
    : {
        from: toInputDate(weekDays.value[0]),
        to: toInputDate(weekDays.value[6]),
      }
);

// A source that couldn't fill everything in one go (patient names looked up
// one by one) answers `complete: false`; asking again fills in the rest.
const MAX_FILL_REQUESTS = 10;

let requestId = 0;
const fetchAgenda = async () => {
  if (!date.value) return;
  requestId += 1;
  const current = requestId;
  loading.value = true;
  error.value = null;
  try {
    for (let attempt = 0; attempt < MAX_FILL_REQUESTS; attempt += 1) {
      // eslint-disable-next-line no-await-in-loop
      const { data } = await AgendaAPI.fetch(period.value);
      if (current !== requestId) return;
      professionals.value = data.professionals;
      appointments.value = data.appointments;
      units.value = data.units || [];
      blocks.value = data.blocks || [];
      if (data.complete !== false) break;
    }
  } catch (e) {
    if (current !== requestId) return;
    appointments.value = [];
    error.value = e.response?.data?.error || t('AGENDA.ERROR');
  } finally {
    if (current === requestId) loading.value = false;
  }
};

watch(period, fetchAgenda, { immediate: true, deep: true });

// Appointments without a professional (an event created outside Auris in a
// single Google calendar, say) share a column and a filter option of their own.
const NO_PROFESSIONAL = '__none__';
const keyOf = appointment =>
  appointment.professional_id
    ? String(appointment.professional_id)
    : NO_PROFESSIONAL;

// Professionals from the ERP, plus any that only show up in an appointment.
const professionalOptions = computed(() => {
  const options = new Map(professionals.value.map(p => [String(p.id), p.name]));
  appointments.value.forEach(a => {
    const key = keyOf(a);
    if (!options.has(key)) {
      options.set(
        key,
        key === NO_PROFESSIONAL
          ? t('AGENDA.NO_PROFESSIONAL')
          : a.professional_name
      );
    }
  });
  return [...options]
    .map(([id, name]) => ({ id, name: name || id }))
    .sort((a, b) => a.name.localeCompare(b.name, locale.value));
});

const inUnit = (unitIds = []) =>
  !unitId.value || unitIds.some(id => String(id) === unitId.value);

const filteredAppointments = computed(() =>
  appointments.value.filter(
    a =>
      (!professionalId.value || keyOf(a) === professionalId.value) &&
      (!unitId.value || String(a.clinic_unit_id) === unitId.value)
  )
);

// Padrão: every professional of the unit has a column, even on an empty day.
const unitProfessionalIds = computed(() =>
  isPadrao.value
    ? professionals.value
        .filter(p => p.clinic_unit_ids && inUnit(p.clinic_unit_ids))
        .map(p => String(p.id))
    : []
);
const unitIdsOf = key =>
  professionals.value.find(p => String(p.id) === key)?.clinic_unit_ids || [];

// The blocks of a column: the professional's own, plus the whole-unit ones of
// the units they work in (or of the unit filtered on, without a professional).
const columnBlocks = (day, key) =>
  blocks.value
    .filter(block =>
      block.professional_id
        ? key && block.professional_id === key
        : inUnit([block.clinic_unit_id]) &&
          (!key ||
            unitIdsOf(key).some(id => id === block.clinic_unit_id) ||
            !unitIdsOf(key).length)
    )
    .map(block => ({ ...block, ...blockSpan(block, day) }))
    .filter(block => block.end);

const nameOf = id =>
  professionalOptions.value.find(p => p.id === id)?.name || id;

const isPast = day => isBefore(day, startOfToday());

const dayColumns = computed(() => {
  const ids = professionalId.value
    ? [professionalId.value]
    : [
        ...new Set([
          ...unitProfessionalIds.value,
          ...filteredAppointments.value.map(keyOf),
        ]),
      ];
  return ids
    .map(id => ({
      key: id,
      label: nameOf(id),
      past: isPast(selectedDate.value),
      appointments: filteredAppointments.value.filter(a => keyOf(a) === id),
      blocks: columnBlocks(selectedDate.value, id),
    }))
    .sort((a, b) => a.label.localeCompare(b.label, locale.value));
});

const dayLabel = day =>
  new Intl.DateTimeFormat(locale.value, {
    weekday: 'short',
    day: '2-digit',
    month: '2-digit',
  }).format(day);

const weekColumns = computed(() =>
  weekDays.value.map(day => ({
    key: toInputDate(day),
    label: dayLabel(day),
    today: isToday(day),
    past: isPast(day),
    appointments: filteredAppointments.value.filter(a =>
      isSameDay(parseISO(a.starts_at), day)
    ),
    blocks: columnBlocks(day, professionalId.value),
  }))
);

const columns = computed(() =>
  view.value === 'day' ? dayColumns.value : weekColumns.value
);
// How many appointments of the period (and filter) the AI booked.
const aurisCount = computed(
  () => filteredAppointments.value.filter(bookedByAuris).length
);

const isEmpty = computed(
  () =>
    !loading.value &&
    !error.value &&
    !filteredAppointments.value.length &&
    !(view.value === 'day' && dayColumns.value.length)
);

const shiftDate = direction => {
  const days = view.value === 'day' ? 1 : 7;
  date.value = toInputDate(addDays(selectedDate.value, direction * days));
};
const goToday = () => {
  date.value = toInputDate(new Date());
};

const periodTitle = computed(() => {
  const formatter = new Intl.DateTimeFormat(locale.value, {
    weekday: view.value === 'day' ? 'long' : undefined,
    day: '2-digit',
    month: 'long',
    year: 'numeric',
  });
  if (view.value === 'day') return formatter.format(selectedDate.value);
  return `${dayLabel(weekDays.value[0])} – ${dayLabel(weekDays.value[6])}`;
});

const appointmentDialog = ref(null);
const formDialog = ref(null);
const blockDialog = ref(null);
const unblockDialog = ref(null);
const selectedBlock = ref(null);

const isProfessional = key =>
  professionals.value.some(p => String(p.id) === key && p.clinic_unit_ids);

const newAppointment = (preset = {}) =>
  formDialog.value.open({
    preset: { unitId: unitId.value, date: date.value, ...preset },
  });

// A click on a free spot: the day view knows the professional (its column),
// the week view knows the day.
const bookAt = ({ column, minutes }) => {
  const time = timeOfMinutes(minutes);
  if (view.value === 'day') {
    newAppointment({
      professionalId: isProfessional(column.key) ? column.key : '',
      time,
    });
  } else {
    newAppointment({
      professionalId: professionalId.value,
      date: column.key,
      time,
    });
  }
};

const openUnblock = block => {
  if (!isPadrao.value) return;
  selectedBlock.value = block;
  unblockDialog.value.open();
};

const unblock = async () => {
  await NativeAgendaAPI.deleteBlock(selectedBlock.value.id);
  unblockDialog.value.close();
  fetchAgenda();
};

// `!w-auto !h-8`: the global input/select styles take the whole line.
const CONTROL_CLASS =
  '!mb-0 !w-auto !h-8 !py-0 bg-n-alpha-black2 outline outline-1 outline-n-weak rounded-lg px-3 text-sm text-n-slate-12 focus:outline-n-brand';
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-hidden bg-n-solid-1">
    <div class="px-6 pt-5 pb-4 border-b border-n-weak">
      <div class="flex flex-wrap items-start justify-between gap-3">
        <div>
          <h1
            class="flex flex-wrap items-center gap-2 m-0 text-2xl font-semibold leading-tight text-n-slate-12"
          >
            {{ t('AGENDA.TITLE') }}
            <span
              v-if="isFree"
              class="flex items-center gap-1 px-2 text-xs font-medium leading-5 rounded bg-n-alpha-2 text-n-slate-11"
            >
              <span class="i-lucide-eye size-3.5" />
              {{ t('AGENDA.READ_ONLY') }}
            </span>
          </h1>
          <p class="mt-1 mb-4 text-sm text-n-slate-11">
            {{ t('AGENDA.SUBTITLE') }}
          </p>
        </div>
        <div v-if="isPadrao" class="flex items-center gap-2">
          <Button
            :label="t('AGENDA.BLOCK_TIME')"
            icon="i-lucide-ban"
            variant="outline"
            color="slate"
            size="sm"
            @click="blockDialog.open({ date })"
          />
          <Button
            :label="t('AGENDA.NEW_APPOINTMENT')"
            icon="i-lucide-plus"
            size="sm"
            @click="newAppointment()"
          />
        </div>
        <div v-if="isFree" class="flex items-center gap-2">
          <Button
            :label="t('AGENDA.BLOCK_TIME')"
            icon="i-lucide-lock"
            variant="outline"
            color="slate"
            size="sm"
            @click="openInvite('agenda_block')"
          />
          <Button
            :label="t('AGENDA.NEW_APPOINTMENT')"
            icon="i-lucide-lock"
            size="sm"
            @click="openInvite('agenda_new')"
          />
        </div>
      </div>
      <div class="flex flex-wrap items-center gap-3">
        <div
          class="flex p-0.5 rounded-lg bg-n-alpha-black2 outline outline-1 outline-n-weak"
        >
          <button
            v-for="option in ['day', 'week']"
            :key="option"
            type="button"
            class="h-7 px-3 text-sm rounded-md text-n-slate-11"
            :class="{
              'bg-n-solid-1 text-n-slate-12 font-medium shadow-sm':
                view === option,
            }"
            @click="view = option"
          >
            {{ t(`AGENDA.VIEW.${option.toUpperCase()}`) }}
          </button>
        </div>
        <div class="flex items-center gap-1">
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
            @click="goToday"
          />
          <Button
            icon="i-lucide-chevron-right"
            variant="ghost"
            color="slate"
            size="sm"
            :aria-label="t('AGENDA.NEXT')"
            @click="shiftDate(1)"
          />
        </div>
        <input
          v-model="date"
          type="date"
          :aria-label="t('AGENDA.DATE')"
          :class="CONTROL_CLASS"
        />
        <select
          v-if="units.length > 1"
          v-model="unitId"
          :aria-label="t('AGENDA.UNIT')"
          :class="CONTROL_CLASS"
          class="pr-9"
        >
          <option value="">{{ t('AGENDA.ALL_UNITS') }}</option>
          <option v-for="unit in units" :key="unit.id" :value="String(unit.id)">
            {{ unit.name }}
          </option>
        </select>
        <select
          v-model="professionalId"
          :aria-label="t('AGENDA.PROFESSIONAL')"
          :class="CONTROL_CLASS"
          class="pr-9 min-w-56"
        >
          <option value="">{{ t('AGENDA.ALL_PROFESSIONALS') }}</option>
          <option
            v-for="option in professionalOptions"
            :key="option.id"
            :value="option.id"
          >
            {{ option.name }}
          </option>
        </select>
        <span class="text-sm font-medium capitalize text-n-slate-12">
          {{ periodTitle }}
        </span>
        <span
          v-if="aurisCount"
          class="flex items-center gap-1.5 text-sm text-n-slate-11"
        >
          <span
            class="px-1.5 text-xs font-semibold leading-5 text-white rounded bg-n-brand"
          >
            {{ t('AGENDA.AURIS.BADGE') }}
          </span>
          {{
            t('AGENDA.AURIS.COUNT', {
              count: aurisCount,
              total: filteredAppointments.length,
            })
          }}
        </span>
        <Spinner v-if="loading" class="size-4 text-n-slate-10" />
      </div>
    </div>

    <div
      v-if="error"
      class="px-4 py-3 mx-6 mt-4 text-sm rounded-lg bg-n-ruby-3 text-n-ruby-12"
    >
      {{ error }}
    </div>
    <p
      v-else-if="isEmpty && view === 'day'"
      class="px-6 py-10 text-sm text-center text-n-slate-11"
    >
      {{ t('AGENDA.EMPTY_DAY') }}
    </p>
    <div
      v-else-if="!(loading && !appointments.length)"
      class="flex-1 overflow-auto"
    >
      <AgendaGrid
        :columns="columns"
        :show-professional="view === 'week' && !professionalId"
        :locale="locale"
        :bookable="isPadrao"
        @select="appointmentDialog.open($event)"
        @slot="bookAt"
        @select-block="openUnblock"
      />
    </div>
    <AppointmentDialog
      ref="appointmentDialog"
      :locale="locale"
      :locked="isFree"
      @locked="openInvite('agenda_edit')"
      @edit="formDialog.open({ mode: 'edit', appointment: $event })"
      @reschedule="formDialog.open({ mode: 'reschedule', appointment: $event })"
      @changed="fetchAgenda"
    />
    <template v-if="isPadrao">
      <AppointmentFormDialog
        ref="formDialog"
        :units="units"
        :professionals="professionals"
        @saved="fetchAgenda"
      />
      <ScheduleBlockDialog
        ref="blockDialog"
        :units="units"
        :professionals="professionals"
        @saved="fetchAgenda"
      />
      <Dialog
        ref="unblockDialog"
        type="alert"
        :title="t('AGENDA.UNBLOCK.TITLE')"
        :description="selectedBlock?.reason || t('AGENDA.BLOCKED')"
        :confirm-button-label="t('AGENDA.UNBLOCK.CONFIRM')"
        @confirm="unblock"
      />
    </template>
    <UpgradeInviteDialog ref="upgradeInvite" />
  </div>
</template>
