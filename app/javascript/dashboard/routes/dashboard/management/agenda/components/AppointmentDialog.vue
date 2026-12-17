<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import NativeAgendaAPI from 'dashboard/api/nativeAgenda';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import { statusKey } from '../agendaLayout';

// The basic data of one appointment, the same for every ERP (the shape of
// Agenda::Source). On the Free plan (`locked`) an "Editar" with a padlock asks the
// parent for the upgrade invite. On the Padrão plan an appointment the Agenda can
// change (`editable`, not mirrored from the clinic's system) gets its actions:
// confirm, arrived, attended, no-show, edit, reschedule and cancel (with a reason).
const props = defineProps({
  locale: { type: String, default: 'en' },
  locked: { type: Boolean, default: false },
});
const emit = defineEmits(['locked', 'edit', 'reschedule', 'changed']);

const { t } = useI18n();
const route = useRoute();
const dialogRef = ref(null);
const appointment = ref(null);
const cancelling = ref(false);
const cancelReason = ref('');
const busy = ref(false);
const error = ref('');

const OPEN_STATUSES = ['scheduled', 'rescheduled', 'confirmed'];
const isOpen = computed(() =>
  OPEN_STATUSES.includes(appointment.value?.status)
);
const actions = computed(() => {
  const item = appointment.value;
  if (!item?.editable || !isOpen.value) return [];
  return [
    item.status !== 'confirmed' && { key: 'confirm', icon: 'i-lucide-check' },
    !item.arrived_at && { key: 'arrive', icon: 'i-lucide-log-in' },
    { key: 'attend', icon: 'i-lucide-circle-check-big' },
    { key: 'no_show', icon: 'i-lucide-user-x' },
  ].filter(Boolean);
});
const readOnlyNotice = computed(
  () => !props.locked && appointment.value && !appointment.value.editable
);

const act = async (action, data = {}) => {
  busy.value = true;
  error.value = '';
  try {
    await NativeAgendaAPI.act(appointment.value.appointment_id, action, data);
    dialogRef.value.close();
    emit('changed');
  } catch (e) {
    error.value = e.response?.data?.error || t('AGENDA.FORM.ERROR');
  } finally {
    busy.value = false;
  }
};

const confirmCancel = () => act('cancel', { reason: cancelReason.value });

const openForm = name => {
  dialogRef.value.close();
  emit(name, appointment.value);
};

const formatDate = value =>
  new Intl.DateTimeFormat(props.locale, {
    weekday: 'long',
    day: '2-digit',
    month: 'long',
    year: 'numeric',
  }).format(new Date(value));

const formatTime = value =>
  value
    ? new Intl.DateTimeFormat(props.locale, {
        hour: '2-digit',
        minute: '2-digit',
      }).format(new Date(value))
    : null;

const OPTIONAL_ROWS = ['UNIT', 'NOTES', 'CANCEL_REASON'];

const rows = computed(() => {
  const item = appointment.value;
  if (!item) return [];
  return [
    { key: 'PATIENT', value: item.patient_name },
    { key: 'PROFESSIONAL', value: item.professional_name },
    { key: 'DATE', value: formatDate(item.starts_at) },
    { key: 'STARTS_AT', value: formatTime(item.starts_at) },
    { key: 'ENDS_AT', value: formatTime(item.ends_at) },
    { key: 'PROCEDURE', value: item.procedure_name },
    {
      key: 'STATUS',
      value: t(`AGENDA.STATUS.${statusKey(item)}`),
    },
    { key: 'UNIT', value: item.clinic_unit_name },
    { key: 'NOTES', value: item.notes },
    { key: 'CANCEL_REASON', value: item.cancel_reason },
  ].filter(row => row.value || !OPTIONAL_ROWS.includes(row.key));
});

const conversationRoute = computed(() => ({
  name: 'inbox_conversation',
  params: {
    accountId: route.params.accountId,
    conversation_id: appointment.value?.auris_conversation_id,
  },
}));

const editLocked = () => {
  dialogRef.value.close();
  emit('locked');
};

const open = item => {
  appointment.value = item;
  cancelling.value = false;
  cancelReason.value = '';
  error.value = '';
  dialogRef.value?.open();
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('AGENDA.APPOINTMENT.TITLE')"
    :confirm-button-label="t('AGENDA.APPOINTMENT.CLOSE')"
    :show-cancel-button="false"
    width="md"
    @confirm="dialogRef.close()"
  >
    <dl class="grid grid-cols-[auto_1fr] gap-x-6 gap-y-3 m-0 text-sm">
      <template v-for="row in rows" :key="row.key">
        <dt class="text-n-slate-11">
          {{ t(`AGENDA.APPOINTMENT.${row.key}`) }}
        </dt>
        <dd class="m-0 font-medium first-letter:uppercase text-n-slate-12">
          {{ row.value || '—' }}
        </dd>
      </template>
    </dl>
    <div
      v-if="appointment?.auris_conversation_id"
      class="flex items-center justify-between gap-3 p-3 mt-4 rounded-lg bg-n-alpha-1"
    >
      <span class="flex items-center gap-2 text-sm text-n-slate-12">
        <span
          class="px-1.5 text-xs font-semibold leading-5 text-white rounded bg-n-brand"
        >
          {{ t('AGENDA.AURIS.BADGE') }}
        </span>
        {{ t('AGENDA.AURIS.BOOKED') }}
      </span>
      <router-link :to="conversationRoute">
        <Button
          :label="t('AGENDA.AURIS.OPEN_CONVERSATION')"
          icon="i-lucide-message-circle"
          variant="link"
          size="sm"
        />
      </router-link>
    </div>
    <div
      v-if="appointment?.created_via === 'ai'"
      class="flex items-center gap-2 mt-3 text-sm text-n-slate-11"
    >
      <span class="i-lucide-bot size-4" />
      {{ t('AGENDA.AI_BOOKED') }}
    </div>
    <p
      v-if="readOnlyNotice"
      class="flex items-center gap-2 mt-4 mb-0 text-sm text-n-slate-11"
    >
      <span class="i-lucide-lock size-4" />
      {{ t('AGENDA.APPOINTMENT.MIRRORED') }}
    </p>
    <div v-if="appointment?.editable" class="flex flex-col gap-3 mt-4">
      <div class="flex flex-wrap gap-2">
        <Button
          v-for="action in actions"
          :key="action.key"
          :label="t(`AGENDA.ACTIONS.${action.key.toUpperCase()}`)"
          :icon="action.icon"
          size="sm"
          variant="outline"
          color="slate"
          :is-loading="busy"
          @click="act(action.key)"
        />
      </div>
      <div class="flex flex-wrap gap-2">
        <Button
          :label="t('AGENDA.APPOINTMENT.EDIT')"
          icon="i-lucide-pencil"
          size="sm"
          variant="ghost"
          color="slate"
          @click="openForm('edit')"
        />
        <Button
          v-if="isOpen"
          :label="t('AGENDA.ACTIONS.RESCHEDULE')"
          icon="i-lucide-calendar-clock"
          size="sm"
          variant="ghost"
          color="slate"
          @click="openForm('reschedule')"
        />
        <Button
          v-if="isOpen && !cancelling"
          :label="t('AGENDA.ACTIONS.CANCEL')"
          icon="i-lucide-x"
          size="sm"
          variant="ghost"
          color="ruby"
          @click="cancelling = true"
        />
      </div>
      <div v-if="cancelling" class="flex items-end gap-2">
        <Input
          v-model="cancelReason"
          class="flex-1"
          :label="t('AGENDA.ACTIONS.CANCEL_REASON')"
        />
        <Button
          :label="t('AGENDA.ACTIONS.CONFIRM_CANCEL')"
          color="ruby"
          size="sm"
          :disabled="!cancelReason.trim()"
          :is-loading="busy"
          @click="confirmCancel"
        />
      </div>
      <p v-if="error" class="m-0 text-sm text-n-ruby-11">{{ error }}</p>
    </div>
    <div v-if="locked" class="flex justify-end mt-4">
      <Button
        :label="t('AGENDA.APPOINTMENT.EDIT')"
        icon="i-lucide-lock"
        variant="outline"
        color="slate"
        size="sm"
        @click="editLocked"
      />
    </div>
  </Dialog>
</template>
