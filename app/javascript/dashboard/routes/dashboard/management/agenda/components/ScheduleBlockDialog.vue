<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import NativeAgendaAPI from 'dashboard/api/nativeAgenda';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import { toZonedIso, DEFAULT_TIME_ZONE } from '../agendaTime';

// Blocks a period of the native Agenda (Padrão plan): a professional's
// (vacation, meeting) or, without one, the whole unit's (holiday). A professional
// login (`ownTime`) only blocks their own time, so there is no professional to pick.
const props = defineProps({
  units: { type: Array, default: () => [] },
  professionals: { type: Array, default: () => [] },
  ownTime: { type: Boolean, default: false },
});
const emit = defineEmits(['saved']);

const { t } = useI18n();
const dialogRef = ref(null);
const unitId = ref('');
const professionalId = ref('');
const startDate = ref('');
const startTime = ref('08:00');
const endDate = ref('');
const endTime = ref('18:00');
const reason = ref('');
const error = ref('');
const saving = ref(false);

const unit = computed(() =>
  props.units.find(item => String(item.id) === String(unitId.value))
);
const unitProfessionals = computed(() =>
  props.professionals.filter(item =>
    (item.clinic_unit_ids || []).some(id => String(id) === String(unitId.value))
  )
);
const canSave = computed(
  () =>
    unitId.value &&
    startDate.value &&
    startTime.value &&
    endDate.value &&
    endTime.value
);

const open = ({ date } = {}) => {
  unitId.value = props.units.length === 1 ? String(props.units[0].id) : '';
  professionalId.value = '';
  startDate.value = date || '';
  endDate.value = date || '';
  startTime.value = '08:00';
  endTime.value = '18:00';
  reason.value = '';
  error.value = '';
  dialogRef.value.open();
};

const save = async () => {
  const timeZone = unit.value?.timezone || DEFAULT_TIME_ZONE;
  saving.value = true;
  error.value = '';
  try {
    await NativeAgendaAPI.createBlock({
      clinic_unit_id: unitId.value,
      professional_id: professionalId.value || null,
      starts_at: toZonedIso(startDate.value, startTime.value, timeZone),
      ends_at: toZonedIso(endDate.value, endTime.value, timeZone),
      reason: reason.value,
    });
    dialogRef.value.close();
    emit('saved');
  } catch (e) {
    const body = e.response?.data || {};
    error.value = body.error || body.message || t('AGENDA.FORM.ERROR');
  } finally {
    saving.value = false;
  }
};

defineExpose({ open });

const SELECT_CLASS =
  '!mb-0 w-full h-10 px-3 text-sm rounded-lg bg-n-alpha-black2 outline outline-1 outline-n-weak text-n-slate-12 focus:outline-n-brand';
const LABEL_CLASS = 'mb-1 text-sm font-medium text-n-slate-12';
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('AGENDA.BLOCK.TITLE')"
    :confirm-button-label="t('AGENDA.BLOCK.SAVE')"
    :disable-confirm-button="!canSave"
    :is-loading="saving"
    width="md"
    @confirm="save"
  >
    <div class="flex flex-col gap-4">
      <label>
        <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.UNIT') }}</p>
        <select v-model="unitId" :class="SELECT_CLASS">
          <option value="" disabled>{{ t('AGENDA.FORM.CHOOSE') }}</option>
          <option v-for="item in units" :key="item.id" :value="String(item.id)">
            {{ item.name }}
          </option>
        </select>
      </label>
      <label v-if="!ownTime">
        <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.PROFESSIONAL') }}</p>
        <select v-model="professionalId" :class="SELECT_CLASS">
          <option value="">{{ t('AGENDA.BLOCK.WHOLE_UNIT') }}</option>
          <option
            v-for="item in unitProfessionals"
            :key="item.id"
            :value="String(item.id)"
          >
            {{ item.name }}
          </option>
        </select>
      </label>
      <div class="grid grid-cols-2 gap-3">
        <Input
          v-model="startDate"
          type="date"
          :label="t('AGENDA.BLOCK.FROM')"
        />
        <Input v-model="startTime" type="time" :label="t('AGENDA.FORM.TIME')" />
        <Input v-model="endDate" type="date" :label="t('AGENDA.BLOCK.TO')" />
        <Input v-model="endTime" type="time" :label="t('AGENDA.FORM.TIME')" />
      </div>
      <Input
        v-model="reason"
        :label="t('AGENDA.BLOCK.REASON')"
        :placeholder="t('AGENDA.BLOCK.REASON_PLACEHOLDER')"
      />
      <p
        v-if="error"
        class="px-3 py-2 m-0 text-sm rounded-lg bg-n-ruby-3 text-n-ruby-12"
      >
        {{ error }}
      </p>
    </div>
  </Dialog>
</template>
