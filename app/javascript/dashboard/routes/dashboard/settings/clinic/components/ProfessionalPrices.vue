<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ProfessionalsAPI from 'dashboard/api/professionals';
import Button from 'dashboard/components-next/button/Button.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import {
  INSURANCE_ONLY_STATES,
  PROFESSIONAL_PRICE_STATES,
  fromCents,
  toCents,
} from '../helpers';

// The professional's price lines in this unit: procedure × insurer × plan, one line saved at a time.
// A procedure with no line uses its base price for private patients.
const props = defineProps({
  professionalId: { type: Number, default: null },
  unitId: { type: Number, required: true },
  saved: { type: Boolean, default: false },
  procedures: { type: Array, default: () => [] },
  insurers: { type: Array, default: () => [] },
  disabled: { type: Boolean, default: false },
});

const { t } = useI18n();
const lines = ref([]);
const savingIndex = ref(null);

const toLine = price => ({
  ...price,
  clinic_insurer_id: price.clinic_insurer_id ?? '',
  clinic_insurance_plan_id: price.clinic_insurance_plan_id ?? '',
  amount: fromCents(price.amount_cents),
  notes: price.notes || '',
});

const procedureOptions = computed(() =>
  props.procedures.map(procedure => ({
    value: procedure.id,
    label: procedure.name,
  }))
);
const insurerOptions = computed(() => [
  { value: '', label: t('CLINIC_SETTINGS.PROFESSIONALS.PRICES.PRIVATE') },
  ...props.insurers.map(insurer => ({
    value: insurer.id,
    label: insurer.name,
  })),
]);
const planOptions = line => [
  { value: '', label: t('CLINIC_SETTINGS.PROFESSIONALS.PRICES.ALL_PLANS') },
  ...(
    props.insurers.find(insurer => insurer.id === line.clinic_insurer_id)
      ?.plans || []
  )
    .filter(plan => plan.active && !plan.excluded)
    .map(plan => ({ value: plan.id, label: plan.name })),
];
const stateOptions = line =>
  PROFESSIONAL_PRICE_STATES.filter(
    state => line.clinic_insurer_id || !INSURANCE_ONLY_STATES.includes(state)
  ).map(value => ({
    value,
    label: t(
      `CLINIC_SETTINGS.PROFESSIONALS.PRICES.STATE.${value.toUpperCase()}`
    ),
  }));
const needsAmount = line => ['amount', 'copay'].includes(line.price_state);

const load = async () => {
  const { data } = await ProfessionalsAPI.prices(
    props.professionalId,
    props.unitId
  );
  lines.value = data.payload.map(toLine);
};

const add = () => {
  lines.value.push(
    toLine({
      clinic_procedure_id: props.procedures[0]?.id,
      price_state: 'amount',
      active: true,
    })
  );
};

const changeInsurer = (line, value) => {
  line.clinic_insurer_id = value;
  line.clinic_insurance_plan_id = '';
  if (!value && INSURANCE_ONLY_STATES.includes(line.price_state)) {
    line.price_state = 'amount';
  }
};

const save = async (line, index) => {
  savingIndex.value = index;
  try {
    const { amount, ...rest } = line;
    const { data } = await ProfessionalsAPI.savePrice(
      props.professionalId,
      props.unitId,
      {
        ...rest,
        clinic_insurer_id: rest.clinic_insurer_id || null,
        clinic_insurance_plan_id: rest.clinic_insurance_plan_id || null,
        amount_cents: needsAmount(line) ? toCents(amount) : null,
      }
    );
    lines.value[index] = toLine(data.payload);
    useAlert(t('CLINIC_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(error.response?.data?.message || t('CLINIC_SETTINGS.SAVE_ERROR'));
  } finally {
    savingIndex.value = null;
  }
};

onMounted(() => props.saved && load());
</script>

<template>
  <p v-if="!saved" class="text-sm text-n-slate-11">
    {{ t('CLINIC_SETTINGS.PROFESSIONALS.PRICES.SAVE_FIRST') }}
  </p>
  <div v-else class="flex flex-col gap-3">
    <div class="flex flex-wrap gap-4 text-sm font-medium text-n-slate-12">
      <span>
        {{ t('CLINIC_FIELD_HELP.PROFESSIONAL.PRICES.TITLE') }}
        <FieldHelp help-key="PROFESSIONAL.PRICES" />
      </span>
      <span>
        {{ t('CLINIC_FIELD_HELP.PROFESSIONAL.PRICE_NOTE.TITLE') }}
        <FieldHelp help-key="PROFESSIONAL.PRICE_NOTE" />
      </span>
    </div>
    <p class="text-xs text-n-slate-11">
      {{ t('CLINIC_SETTINGS.PROFESSIONALS.PRICES.HINT') }}
    </p>
    <div
      v-for="(line, index) in lines"
      :key="line.id || `new-${index}`"
      class="grid items-center grid-cols-1 gap-2 md:grid-cols-[1fr_1fr_1fr_1fr_7rem_1fr_auto]"
    >
      <Select
        v-model="line.clinic_procedure_id"
        class="min-w-0 !w-full [&>select]:w-full"
        :options="procedureOptions"
        :disabled="disabled"
      />
      <Select
        class="min-w-0 !w-full [&>select]:w-full"
        :model-value="line.clinic_insurer_id"
        :options="insurerOptions"
        :disabled="disabled"
        @update:model-value="value => changeInsurer(line, value)"
      />
      <Select
        v-model="line.clinic_insurance_plan_id"
        class="min-w-0 !w-full [&>select]:w-full"
        :options="planOptions(line)"
        :disabled="disabled || !line.clinic_insurer_id"
      />
      <Select
        v-model="line.price_state"
        class="min-w-0 !w-full [&>select]:w-full"
        :options="stateOptions(line)"
        :disabled="disabled"
      />
      <Input
        v-if="needsAmount(line)"
        v-model="line.amount"
        :placeholder="t('CLINIC_SETTINGS.PROCEDURES.BASE_PRICE')"
        :disabled="disabled"
      />
      <span v-else />
      <Input
        v-model="line.notes"
        :placeholder="t('CLINIC_SETTINGS.INSURANCE.NOTES')"
        :disabled="disabled"
      />
      <Button
        v-if="!disabled"
        :label="t('CLINIC_SETTINGS.SAVE')"
        :is-loading="savingIndex === index"
        size="sm"
        @click="save(line, index)"
      />
    </div>
    <Button
      v-if="!disabled && procedures.length"
      class="self-start"
      :label="t('CLINIC_SETTINGS.PROFESSIONALS.PRICES.ADD')"
      icon="i-lucide-plus"
      variant="link"
      size="sm"
      @click="add"
    />
  </div>
</template>
