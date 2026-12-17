<script setup>
import { ref, computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import PatientsAPI from 'dashboard/api/patients';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';

// The patient's insurance cards (Prontuário Auris, Padrão plan): insurer and plan from the
// clinic's registry, number, validity, holder (blank when the patient is the holder) and "primary".
// An expired card is only flagged.
const props = defineProps({
  patientId: { type: [Number, String], required: true },
  readonly: { type: Boolean, default: false },
});

const emit = defineEmits(['change']);

const { t } = useI18n();

const insurances = ref([]);
const insurers = ref([]);
const draft = ref(null);
const saving = ref(false);

const load = async () => {
  const { data } = await PatientsAPI.insurances(props.patientId);
  insurances.value = data.payload;
  insurers.value = data.meta.insurers;
  emit('change', insurances.value.length);
};
watch(() => props.patientId, load, { immediate: true });

const insurerOptions = computed(() =>
  insurers.value.map(insurer => ({
    value: insurer.id,
    label: `${insurer.name} · ${insurer.unit_name}`,
  }))
);
const draftInsurer = computed(() =>
  insurers.value.find(insurer => insurer.id === draft.value?.insurer_id)
);
const planOptions = computed(() =>
  (draftInsurer.value?.plans || []).map(plan => ({
    value: plan.id,
    label: plan.name,
  }))
);
const cardRule = computed(() => {
  const insurer = draftInsurer.value;
  if (!insurer?.card_min_digits && !insurer?.card_max_digits) return '';
  return t('PATIENT_PAGE.INSURANCE.CARD_RULE', {
    min: insurer.card_min_digits || 1,
    max: insurer.card_max_digits || '∞',
  });
});

const cardTitle = insurance =>
  [insurance.insurer_name, insurance.insurance_plan_name]
    .filter(Boolean)
    .join(' · ');
const cardDetail = insurance =>
  insurance.card_valid_until
    ? t('PATIENT_PAGE.INSURANCE.CARD_DETAIL', {
        number: insurance.card_number,
        date: insurance.card_valid_until,
      })
    : insurance.card_number;

const edit = (insurance = {}) => {
  draft.value = {
    id: insurance.id,
    insurer_id: insurance.insurer_id || null,
    insurance_plan_id: insurance.insurance_plan_id || null,
    card_number: insurance.card_number || '',
    card_valid_until: insurance.card_valid_until || '',
    holder_name: insurance.holder_name || '',
    primary: insurance.primary ?? !insurances.value.length,
  };
};

const save = async () => {
  saving.value = true;
  try {
    await PatientsAPI.saveInsurance(props.patientId, {
      ...draft.value,
      insurance_plan_id: draft.value.insurance_plan_id || null,
      card_valid_until: draft.value.card_valid_until || null,
    });
    draft.value = null;
    await load();
  } catch (error) {
    useAlert(error.response?.data?.message || t('PATIENT_PAGE.ERROR'));
  } finally {
    saving.value = false;
  }
};

const remove = async insurance => {
  await PatientsAPI.deleteInsurance(props.patientId, insurance.id);
  await load();
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <p v-if="!insurances.length && !draft" class="mb-0 text-sm text-n-slate-11">
      {{ t('PATIENT_PAGE.INSURANCE.EMPTY') }}
    </p>
    <div
      v-for="insurance in insurances"
      :key="insurance.id"
      class="flex items-center gap-3 p-3 border rounded-xl border-n-weak"
    >
      <div class="flex flex-col flex-1 min-w-0 gap-0.5">
        <span class="text-sm font-medium truncate text-n-slate-12">
          {{ cardTitle(insurance) }}
        </span>
        <span class="text-xs text-n-slate-11">
          {{ cardDetail(insurance) }}
        </span>
        <span v-if="insurance.holder_name" class="text-xs text-n-slate-11">
          {{
            t('PATIENT_PAGE.INSURANCE.HOLDER_DETAIL', {
              name: insurance.holder_name,
            })
          }}
        </span>
        <span v-if="insurance.expired" class="text-xs text-n-amber-11">
          {{ t('PATIENT_PAGE.INSURANCE.EXPIRED') }}
        </span>
      </div>
      <span
        v-if="insurance.primary"
        class="px-2 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-12"
      >
        {{ t('PATIENT_PAGE.INSURANCE.PRIMARY') }}
      </span>
      <template v-if="!readonly">
        <Button
          icon="i-lucide-pencil"
          size="sm"
          variant="ghost"
          color="slate"
          @click="edit(insurance)"
        />
        <Button
          icon="i-lucide-trash-2"
          size="sm"
          variant="ghost"
          color="ruby"
          @click="remove(insurance)"
        />
      </template>
    </div>

    <div
      v-if="draft"
      class="grid grid-cols-1 gap-3 p-3 border sm:grid-cols-2 rounded-xl border-n-weak"
    >
      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('PATIENT_PAGE.INSURANCE.INSURER') }}
        </span>
        <Select
          v-model="draft.insurer_id"
          :options="insurerOptions"
          :placeholder="t('PATIENT_PAGE.INSURANCE.INSURER_PLACEHOLDER')"
          @update:model-value="draft.insurance_plan_id = null"
        />
      </div>
      <div class="flex flex-col gap-1">
        <span class="text-sm font-medium text-n-slate-12">
          {{ t('PATIENT_PAGE.INSURANCE.PLAN') }}
        </span>
        <Select
          v-model="draft.insurance_plan_id"
          :options="planOptions"
          :placeholder="t('PATIENT_PAGE.INSURANCE.PLAN_PLACEHOLDER')"
          :disabled="!planOptions.length"
        />
      </div>
      <Input
        v-model="draft.card_number"
        :label="t('PATIENT_PAGE.INSURANCE.CARD_NUMBER')"
        :message="cardRule"
        class="w-full"
      />
      <Input
        v-model="draft.card_valid_until"
        type="date"
        :label="t('PATIENT_PAGE.INSURANCE.VALID_UNTIL')"
        class="w-full"
      />
      <Input
        v-model="draft.holder_name"
        :label="t('PATIENT_PAGE.INSURANCE.HOLDER')"
        :placeholder="t('PATIENT_PAGE.INSURANCE.HOLDER_PLACEHOLDER')"
        class="w-full sm:col-span-2"
      />
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Checkbox v-model="draft.primary" />
        {{ t('PATIENT_PAGE.INSURANCE.PRIMARY') }}
      </label>
      <div class="flex items-center justify-end gap-2 sm:col-span-2">
        <Button
          :label="t('PATIENT_PAGE.INSURANCE.CANCEL')"
          size="sm"
          variant="ghost"
          color="slate"
          @click="draft = null"
        />
        <Button
          :label="t('PATIENT_PAGE.INSURANCE.SAVE')"
          size="sm"
          :is-loading="saving"
          :disabled="!draft.insurer_id || !draft.card_number.trim()"
          @click="save"
        />
      </div>
    </div>
    <p v-if="draft && !insurers.length" class="mb-0 text-xs text-n-amber-11">
      {{ t('PATIENT_PAGE.INSURANCE.NO_INSURERS') }}
    </p>
    <Button
      v-if="!readonly && !draft"
      :label="t('PATIENT_PAGE.INSURANCE.ADD')"
      icon="i-lucide-plus"
      size="sm"
      variant="faded"
      color="slate"
      class="self-start"
      @click="edit()"
    />
  </div>
</template>
