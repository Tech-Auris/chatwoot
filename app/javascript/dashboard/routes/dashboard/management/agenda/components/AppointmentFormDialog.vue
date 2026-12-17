<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { debounce } from '@chatwoot/utils';
import NativeAgendaAPI from 'dashboard/api/nativeAgenda';
import PatientsAPI from 'dashboard/api/patients';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import { toZonedIso, zonedParts, DEFAULT_TIME_ZONE } from '../agendaTime';

// Books, edits or reschedules an appointment of the native Agenda (Padrão plan).
// The server computes the end (procedure duration) and the price; a taken time,
// a block or a time outside the schedule comes back refused, and the team may
// then book it as a walk-in ("encaixe") with an explicit tick.
const props = defineProps({
  units: { type: Array, default: () => [] },
  professionals: { type: Array, default: () => [] },
});
const emit = defineEmits(['saved']);

const { t } = useI18n();
const dialogRef = ref(null);

const mode = ref('new');
const appointmentId = ref(null);
const patient = ref(null);
const patientQuery = ref('');
const patientResults = ref([]);
const unitId = ref('');
const professionalId = ref('');
const procedureId = ref('');
const payer = ref('particular');
const insurerId = ref('');
const planId = ref('');
const date = ref('');
const time = ref('');
const notes = ref('');
const returnVisit = ref(false);
const walkIn = ref(false);
const refusal = ref(null);
const error = ref('');
const saving = ref(false);
const procedures = ref([]);
const insurers = ref([]);
const slots = ref([]);

const WALK_IN_CODES = ['conflict', 'blocked', 'outside_schedule'];

const unit = computed(() =>
  props.units.find(item => String(item.id) === String(unitId.value))
);
const timeZone = computed(() => unit.value?.timezone || DEFAULT_TIME_ZONE);
const unitProfessionals = computed(() =>
  props.professionals.filter(item =>
    (item.clinic_unit_ids || []).some(id => String(id) === String(unitId.value))
  )
);
const plans = computed(
  () =>
    insurers.value
      .find(item => String(item.id) === String(insurerId.value))
      ?.plans?.filter(plan => plan.active && !plan.excluded) || []
);
const showsPlace = computed(() => mode.value !== 'reschedule');
const canSave = computed(
  () =>
    (mode.value !== 'new' || patient.value) &&
    unitId.value &&
    professionalId.value &&
    date.value &&
    time.value &&
    (payer.value === 'particular' || insurerId.value || !procedureId.value)
);
const title = computed(() =>
  t(`AGENDA.FORM.TITLE.${mode.value.toUpperCase()}`)
);

const loadUnitRecords = async () => {
  procedures.value = [];
  insurers.value = [];
  if (!unitId.value) return;
  const [procedureList, insurerList] = await Promise.all([
    ClinicUnitRecordsAPI.list(unitId.value, 'procedures'),
    ClinicUnitRecordsAPI.list(unitId.value, 'insurers'),
  ]);
  procedures.value = procedureList.data.payload.filter(item => item.active);
  insurers.value = insurerList.data.payload.filter(item => item.active);
};

const loadSlots = async () => {
  slots.value = [];
  if (!unitId.value || !professionalId.value || !date.value) return;
  try {
    const { data } = await NativeAgendaAPI.slots({
      from: date.value,
      to: date.value,
      clinic_unit_id: unitId.value,
      professional_id: professionalId.value,
      clinic_procedure_id: procedureId.value || undefined,
    });
    slots.value = data.payload.map(
      slot => zonedParts(slot.starts_at, timeZone.value).time
    );
  } catch {
    slots.value = [];
  }
};

watch(unitId, loadUnitRecords);
watch([unitId, professionalId, procedureId, date], loadSlots);
watch(payer, value => {
  if (value === 'particular') insurerId.value = '';
});
watch(insurerId, () => {
  planId.value = '';
});

const searchPatients = debounce(async () => {
  const query = patientQuery.value.trim();
  if (query.length < 2) {
    patientResults.value = [];
    return;
  }
  const { data } = await PatientsAPI.list({ q: query, per_page: 8 });
  patientResults.value = data.payload;
}, 300);
watch(patientQuery, searchPatients);

const choosePatient = item => {
  patient.value = item;
  patientResults.value = [];
  patientQuery.value = '';
};

const reset = () => {
  patient.value = null;
  patientQuery.value = '';
  patientResults.value = [];
  procedureId.value = '';
  payer.value = 'particular';
  insurerId.value = '';
  planId.value = '';
  notes.value = '';
  returnVisit.value = false;
  walkIn.value = false;
  refusal.value = null;
  error.value = '';
};

// `preset` (new): { unitId, professionalId, date, time };
// `appointment` (edit / reschedule): an appointment of the agenda.
const open = ({ mode: openMode = 'new', appointment, preset = {} } = {}) => {
  reset();
  mode.value = openMode;
  appointmentId.value = appointment?.appointment_id || null;
  unitId.value = String(
    appointment?.clinic_unit_id ||
      preset.unitId ||
      (props.units.length === 1 ? props.units[0].id : '')
  );
  professionalId.value = String(
    appointment?.professional_id || preset.professionalId || ''
  );
  if (appointment) {
    const parts = zonedParts(appointment.starts_at, timeZone.value);
    date.value = parts.date;
    time.value = parts.time;
    notes.value = appointment.notes || '';
  } else {
    date.value = preset.date || '';
    time.value = preset.time || '';
  }
  dialogRef.value.open();
};

const payload = () => {
  const data = {
    starts_at: toZonedIso(date.value, time.value, timeZone.value),
    walk_in: walkIn.value,
  };
  if (mode.value === 'reschedule') return data;
  Object.assign(data, {
    clinic_unit_id: unitId.value,
    professional_id: professionalId.value,
    notes: notes.value,
    return_visit: returnVisit.value,
  });
  if (mode.value === 'new') data.patient_id = patient.value.id;
  if (procedureId.value) {
    data.procedures = [
      {
        clinic_procedure_id: procedureId.value,
        clinic_insurer_id: insurerId.value || null,
        clinic_insurance_plan_id: planId.value || null,
      },
    ];
  }
  return data;
};

const save = async () => {
  saving.value = true;
  error.value = '';
  try {
    if (mode.value === 'new') await NativeAgendaAPI.create(payload());
    else if (mode.value === 'edit')
      await NativeAgendaAPI.update(appointmentId.value, payload());
    else
      await NativeAgendaAPI.act(appointmentId.value, 'reschedule', payload());
    dialogRef.value.close();
    emit('saved');
  } catch (e) {
    const body = e.response?.data || {};
    refusal.value = WALK_IN_CODES.includes(body.code) ? body.code : null;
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
    :title="title"
    :confirm-button-label="t('AGENDA.FORM.SAVE')"
    :disable-confirm-button="!canSave"
    :is-loading="saving"
    width="lg"
    overflow-y-auto
    @confirm="save"
  >
    <div class="flex flex-col gap-4">
      <div v-if="mode === 'new'">
        <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.PATIENT') }}</p>
        <div
          v-if="patient"
          class="flex items-center justify-between gap-2 px-3 py-2 rounded-lg bg-n-alpha-1"
        >
          <span class="text-sm text-n-slate-12">{{ patient.full_name }}</span>
          <Button
            :label="t('AGENDA.FORM.CHANGE')"
            variant="link"
            size="sm"
            @click="patient = null"
          />
        </div>
        <template v-else>
          <Input
            v-model="patientQuery"
            :placeholder="t('AGENDA.FORM.PATIENT_SEARCH')"
          />
          <ul
            v-if="patientResults.length"
            class="p-1 mt-1 mb-0 list-none border rounded-lg border-n-weak"
          >
            <li v-for="item in patientResults" :key="item.id">
              <button
                type="button"
                class="w-full px-2 py-1.5 text-sm text-left rounded-md hover:bg-n-alpha-2 text-n-slate-12"
                @click="choosePatient(item)"
              >
                {{ item.full_name }}
                <span class="text-n-slate-11">{{ item.phone_number }}</span>
              </button>
            </li>
          </ul>
        </template>
      </div>

      <div v-if="showsPlace" class="grid grid-cols-2 gap-3">
        <label>
          <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.UNIT') }}</p>
          <select v-model="unitId" :class="SELECT_CLASS">
            <option value="" disabled>{{ t('AGENDA.FORM.CHOOSE') }}</option>
            <option
              v-for="item in units"
              :key="item.id"
              :value="String(item.id)"
            >
              {{ item.name }}
            </option>
          </select>
        </label>
        <label>
          <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.PROFESSIONAL') }}</p>
          <select v-model="professionalId" :class="SELECT_CLASS">
            <option value="" disabled>{{ t('AGENDA.FORM.CHOOSE') }}</option>
            <option
              v-for="item in unitProfessionals"
              :key="item.id"
              :value="String(item.id)"
            >
              {{ item.name }}
            </option>
          </select>
        </label>
        <label>
          <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.PROCEDURE') }}</p>
          <select v-model="procedureId" :class="SELECT_CLASS">
            <option value="">
              {{
                mode === 'edit'
                  ? t('AGENDA.FORM.KEEP_PROCEDURE')
                  : t('AGENDA.FORM.NO_PROCEDURE')
              }}
            </option>
            <option
              v-for="item in procedures"
              :key="item.id"
              :value="String(item.id)"
            >
              {{ item.name }}
            </option>
          </select>
        </label>
        <label>
          <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.PAYER') }}</p>
          <select v-model="payer" :class="SELECT_CLASS">
            <option value="particular">
              {{ t('AGENDA.FORM.PARTICULAR') }}
            </option>
            <option value="insurance">{{ t('AGENDA.FORM.INSURANCE') }}</option>
          </select>
        </label>
        <template v-if="payer === 'insurance'">
          <label>
            <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.INSURER') }}</p>
            <select v-model="insurerId" :class="SELECT_CLASS">
              <option value="" disabled>{{ t('AGENDA.FORM.CHOOSE') }}</option>
              <option
                v-for="item in insurers"
                :key="item.id"
                :value="String(item.id)"
              >
                {{ item.name }}
              </option>
            </select>
          </label>
          <label>
            <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.PLAN') }}</p>
            <select v-model="planId" :class="SELECT_CLASS">
              <option value="">{{ t('AGENDA.FORM.ANY_PLAN') }}</option>
              <option
                v-for="item in plans"
                :key="item.id"
                :value="String(item.id)"
              >
                {{ item.name }}
              </option>
            </select>
          </label>
        </template>
      </div>

      <div class="grid grid-cols-2 gap-3">
        <Input v-model="date" type="date" :label="t('AGENDA.FORM.DATE')" />
        <Input v-model="time" type="time" :label="t('AGENDA.FORM.TIME')" />
      </div>
      <div v-if="slots.length">
        <p :class="LABEL_CLASS">{{ t('AGENDA.FORM.FREE_SLOTS') }}</p>
        <div class="flex flex-wrap gap-1.5">
          <button
            v-for="slot in slots"
            :key="slot"
            type="button"
            class="px-2 text-xs leading-6 rounded-md outline outline-1"
            :class="
              slot === time
                ? 'bg-n-brand text-white outline-n-brand'
                : 'outline-n-weak text-n-slate-12 hover:bg-n-alpha-2'
            "
            @click="time = slot"
          >
            {{ slot }}
          </button>
        </div>
      </div>
      <p v-else-if="professionalId && date" class="m-0 text-xs text-n-slate-11">
        {{ t('AGENDA.FORM.NO_FREE_SLOTS') }}
      </p>

      <template v-if="mode !== 'reschedule'">
        <TextArea
          v-model="notes"
          :label="t('AGENDA.FORM.NOTES')"
          :max-length="1000"
        />
        <label class="flex items-center gap-2 text-sm text-n-slate-12">
          <Checkbox v-model="returnVisit" />
          {{ t('AGENDA.FORM.RETURN_VISIT') }}
        </label>
      </template>

      <div
        v-if="error"
        class="flex flex-col gap-2 px-3 py-2 text-sm rounded-lg bg-n-ruby-3 text-n-ruby-12"
      >
        {{ error }}
        <label
          v-if="refusal"
          class="flex items-center gap-2 font-medium text-n-slate-12"
        >
          <Checkbox v-model="walkIn" />
          {{ t('AGENDA.FORM.WALK_IN') }}
        </label>
      </div>
    </div>
  </Dialog>
</template>
