<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ClinicUnitsAPI from 'dashboard/api/clinicUnits';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import ErpLinkSummary from 'dashboard/components-next/clinic/ErpLinkSummary.vue';
import InsurerEditor from './InsurerEditor.vue';
import PaymentSection from './PaymentSection.vue';
import PriceTablesSection from './PriceTablesSection.vue';
import { INSURANCE_ACCEPTANCES } from '../helpers';

// Convênios e pagamento: saved section by section, apart from the unit form.
const props = defineProps({
  unit: { type: Object, required: true },
  disabled: { type: Boolean, default: false },
});

const emit = defineEmits(['updated']);
const { t } = useI18n();

const insurers = ref([]);
const procedures = ref([]);
const editing = ref(null);
const isSaving = ref(false);
const unlinkedOnly = ref(false);

const linkGroups = computed(() => [
  { label: t('CLINIC_SETTINGS.ERP_LINK.INSURERS'), records: insurers.value },
  {
    label: t('CLINIC_SETTINGS.ERP_LINK.PLANS'),
    records: insurers.value.flatMap(insurer => insurer.plans),
  },
]);
// "Sem vínculo": the insurer or one of its active plans has no code.
const visibleInsurers = computed(() =>
  insurers.value.filter(
    insurer =>
      !unlinkedOnly.value ||
      !insurer.integration_code ||
      insurer.plans.some(plan => plan.active && !plan.integration_code)
  )
);

const acceptanceOptions = computed(() =>
  INSURANCE_ACCEPTANCES.map(value => ({
    value,
    label: t(`CLINIC_SETTINGS.INSURANCE.ACCEPTANCE.${value.toUpperCase()}`),
  }))
);

const acceptance = computed({
  get: () => props.unit.insurance_acceptance,
  set: async value => {
    const { data } = await ClinicUnitsAPI.update(props.unit.id, {
      insurance_acceptance: value,
    });
    emit('updated', data.payload);
  },
});

const loadInsurers = async () => {
  const { data } = await ClinicUnitRecordsAPI.list(props.unit.id, 'insurers');
  insurers.value = data.payload;
};

// The unit's procedures, to pick the ones an insurer that covers them all does not cover.
const loadProcedures = async () => {
  const { data } = await ClinicUnitRecordsAPI.list(props.unit.id, 'procedures');
  procedures.value = data.payload;
};

const newInsurer = () => {
  editing.value = {
    name: '',
    plans_scope: 'all',
    procedures_scope: 'listed',
    active: true,
    card_validity_required: false,
    plans: [],
    procedure_exclusions: [],
  };
};

const saveInsurer = async insurer => {
  isSaving.value = true;
  try {
    await ClinicUnitRecordsAPI.save(props.unit.id, 'insurers', insurer);
    editing.value = null;
    await loadInsurers();
    useAlert(t('CLINIC_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(error.response?.data?.message || t('CLINIC_SETTINGS.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};

const planSummary = insurer =>
  t(
    `CLINIC_SETTINGS.INSURANCE.PLANS_SCOPE.${insurer.plans_scope.toUpperCase()}`
  ) +
  (insurer.plans.some(plan => plan.excluded)
    ? ` · ${t('CLINIC_SETTINGS.INSURANCE.EXCEPT', {
        plans: insurer.plans
          .filter(plan => plan.excluded)
          .map(plan => plan.name)
          .join(', '),
      })}`
    : '') +
  (insurer.procedures_scope === 'all'
    ? ` · ${t('CLINIC_SETTINGS.INSURANCE.ALL_PROCEDURES_SUMMARY', {
        n: insurer.procedure_exclusions.length,
      })}`
    : '');

onMounted(() => Promise.all([loadInsurers(), loadProcedures()]));
</script>

<template>
  <div class="flex flex-col gap-6">
    <PaymentSection :unit-id="unit.id" :disabled="disabled" />
    <PriceTablesSection :unit-id="unit.id" :disabled="disabled" />

    <section class="flex flex-col gap-3">
      <div class="flex flex-wrap items-center justify-between gap-3">
        <h3
          class="text-sm font-semibold"
          :class="acceptance === 'unset' ? 'text-n-ruby-11' : 'text-n-slate-12'"
        >
          {{ t('CLINIC_SETTINGS.INSURANCE.TITLE') }}
        </h3>
        <Select
          v-model="acceptance"
          :options="acceptanceOptions"
          :disabled="disabled"
        />
      </div>
      <template v-if="acceptance !== 'none'">
        <ErpLinkSummary v-model="unlinkedOnly" :groups="linkGroups" />
        <div
          v-for="insurer in visibleInsurers"
          :key="insurer.id"
          class="flex flex-col gap-2"
        >
          <InsurerEditor
            v-if="editing && editing.id === insurer.id"
            :insurer="insurer"
            :procedures="procedures"
            :disabled="disabled"
            :is-saving="isSaving"
            @save="saveInsurer"
            @cancel="editing = null"
          />
          <button
            v-else
            type="button"
            class="flex items-center justify-between gap-3 px-3 py-2 text-left rounded-lg outline outline-1 outline-n-weak hover:bg-n-alpha-1"
            @click="editing = insurer"
          >
            <span class="flex flex-col">
              <span
                class="text-sm text-n-slate-12"
                :class="{ 'line-through': !insurer.active }"
              >
                {{ insurer.name }}
              </span>
              <span class="text-xs text-n-slate-11">
                {{ planSummary(insurer) }}
              </span>
            </span>
            <span class="text-xs text-n-slate-11">
              {{
                t('CLINIC_SETTINGS.INSURANCE.PLAN_COUNT', {
                  n: insurer.plans.length,
                })
              }}
            </span>
          </button>
        </div>
        <InsurerEditor
          v-if="editing && !editing.id"
          :insurer="editing"
          :procedures="procedures"
          :disabled="disabled"
          :is-saving="isSaving"
          @save="saveInsurer"
          @cancel="editing = null"
        />
        <Button
          v-if="!disabled && !editing"
          class="self-start"
          :label="t('CLINIC_SETTINGS.INSURANCE.ADD_INSURER')"
          icon="i-lucide-plus"
          variant="link"
          size="sm"
          @click="newInsurer"
        />
      </template>
    </section>
  </div>
</template>
