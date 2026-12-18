<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import ProfessionalsAPI from 'dashboard/api/professionals';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import ErpLinkSummary from 'dashboard/components-next/clinic/ErpLinkSummary.vue';
import ProfessionalEditor from './ProfessionalEditor.vue';
import { toProfessionalForm, toProfessionalPayload } from '../helpers';

// Profissionais: the ones who work in this unit, each saved on its own.
const props = defineProps({
  unit: { type: Object, required: true },
  disabled: { type: Boolean, default: false },
});

const emit = defineEmits(['updated']);
const { t } = useI18n();
// The login status of each professional (Sem login / Convite enviado / Com login), Padrão plan.
const { isPadrao } = useErpPlan();
const loginStatus = professional =>
  (professional.access?.status || 'none').toUpperCase();

const professionals = ref([]);
const specialties = ref([]);
const insurers = ref([]);
const procedures = ref([]);
const editing = ref(null);
const linkId = ref('');
const isSaving = ref(false);
const unlinkedOnly = ref(false);

const inUnit = professional =>
  professional.units.some(link => link.clinic_unit_id === props.unit.id);
const savedInUnit = computed(() => {
  const saved = professionals.value.find(item => item.id === editing.value?.id);
  return !!saved && inUnit(saved);
});
const unitProfessionals = computed(() => professionals.value.filter(inUnit));
const visibleProfessionals = computed(() =>
  unitProfessionals.value.filter(
    professional => !unlinkedOnly.value || !professional.integration_code
  )
);
const linkOptions = computed(() => [
  { value: '', label: t('CLINIC_SETTINGS.PROFESSIONALS.LINK_EXISTING') },
  ...professionals.value
    .filter(professional => !inUnit(professional))
    .map(professional => ({
      value: professional.id,
      label: professional.name,
    })),
]);

const load = async () => {
  const [professionalResponse, insurerResponse, procedureResponse] =
    await Promise.all([
      ProfessionalsAPI.getAll(),
      ClinicUnitRecordsAPI.list(props.unit.id, 'insurers'),
      ClinicUnitRecordsAPI.list(props.unit.id, 'procedures'),
    ]);
  professionals.value = professionalResponse.data.payload;
  specialties.value = professionalResponse.data.specialties;
  insurers.value = insurerResponse.data.payload;
  procedures.value = procedureResponse.data.payload;
};

const save = async form => {
  isSaving.value = true;
  try {
    const payload = toProfessionalPayload(form, props.unit.id);
    await (form.id
      ? ProfessionalsAPI.update(form.id, payload)
      : ProfessionalsAPI.create(payload));
    editing.value = null;
    await load();
    emit('updated');
    useAlert(t('CLINIC_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(error.response?.data?.message || t('CLINIC_SETTINGS.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};

const unitLink = () => ({
  clinic_unit_id: props.unit.id,
  insurers_scope: 'all',
  schedules: [],
  insurers: [],
});

const add = () => {
  editing.value = toProfessionalForm({ units: [unitLink()] });
};

const edit = professional => {
  editing.value = toProfessionalForm(professional);
};

// A professional who already works in another unit gets this one too.
const linkExisting = () => {
  const professional = professionals.value.find(
    item => item.id === linkId.value
  );
  linkId.value = '';
  const form = toProfessionalForm(professional);
  form.units.push(unitLink());
  editing.value = form;
};

const subtitle = professional =>
  [
    professional.specialties.join(', '),
    professional.council &&
      `${professional.council} ${professional.council_number || ''}`.trim(),
  ]
    .filter(Boolean)
    .join(' · ');

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-4">
    <ProfessionalEditor
      v-if="editing"
      :professional="editing"
      :unit="unit"
      :specialties="specialties"
      :insurers="insurers"
      :procedures="procedures"
      :disabled="disabled"
      :is-saving="isSaving"
      :saved-in-unit="savedInUnit"
      @save="save"
      @cancel="editing = null"
      @access-changed="load"
    />
    <template v-else>
      <div v-if="!disabled" class="flex flex-wrap items-center gap-3">
        <Button
          :label="t('CLINIC_SETTINGS.PROFESSIONALS.ADD')"
          icon="i-lucide-plus"
          size="sm"
          @click="add"
        />
        <Select
          v-if="linkOptions.length > 1"
          v-model="linkId"
          :options="linkOptions"
          @update:model-value="value => value && linkExisting()"
        />
      </div>
      <ErpLinkSummary
        v-model="unlinkedOnly"
        :groups="[{ records: unitProfessionals }]"
      />
      <p v-if="!unitProfessionals.length" class="text-sm text-n-slate-11">
        {{ t('CLINIC_SETTINGS.PROFESSIONALS.EMPTY') }}
      </p>
      <button
        v-for="professional in visibleProfessionals"
        :key="professional.id"
        type="button"
        class="flex flex-col gap-1 px-3 py-2 text-left rounded-lg outline outline-1 outline-n-weak hover:bg-n-alpha-1"
        @click="edit(professional)"
      >
        <span
          class="text-sm text-n-slate-12"
          :class="{ 'line-through': !professional.active }"
        >
          {{ professional.name }}
        </span>
        <span class="text-xs text-n-slate-11">
          {{ subtitle(professional) }}
        </span>
        <span v-if="isPadrao" class="text-xs text-n-slate-11">
          {{
            t(`PROFESSIONAL_PORTAL.ACCESS.STATUS.${loginStatus(professional)}`)
          }}
        </span>
      </button>
    </template>
  </div>
</template>
