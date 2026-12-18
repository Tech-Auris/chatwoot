<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import ListEditor from './ListEditor.vue';
import PolicyList from './PolicyList.vue';
import { BOOKING_FIELDS, LIMITS, MINUTE_OPTIONS } from '../helpers';

defineProps({ disabled: { type: Boolean, default: false } });

const form = defineModel({ type: Object, required: true });
const { t } = useI18n();

const minuteOptions = computed(() => [
  { value: '', label: t('CLINIC_SETTINGS.NOT_INFORMED') },
  ...MINUTE_OPTIONS.map(value => ({
    value,
    label: t('CLINIC_SETTINGS.POLICIES.MINUTES', { n: value }),
  })),
]);

const POLICY_LISTS = [
  {
    key: 'RESCHEDULING',
    state: 'rescheduling_policy_state',
    rules: 'rescheduling_rules',
  },
  {
    key: 'CANCELLATION',
    state: 'cancellation_policy_state',
    rules: 'cancellation_rules',
  },
  { key: 'NO_SHOW', state: 'no_show_policy_state', rules: 'no_show_rules' },
];

const toggleBookingField = (field, checked) => {
  const fields = form.value.required_booking_fields.filter(f => f !== field);
  form.value.required_booking_fields = checked ? [...fields, field] : fields;
};
</script>

<template>
  <div class="flex flex-col gap-6">
    <section class="grid grid-cols-1 gap-3 md:grid-cols-3">
      <label class="flex flex-col gap-1 text-sm text-n-slate-12">
        <span>
          {{ t('CLINIC_SETTINGS.POLICIES.ARRIVAL_ADVANCE') }}
          <FieldHelp help-key="UNIT.POLICIES" />
        </span>
        <Select
          v-model="form.arrival_advance_minutes"
          class="!w-full [&>select]:w-full"
          :options="minuteOptions"
          :disabled="disabled"
        />
      </label>
      <label
        class="flex flex-col gap-1 text-sm"
        :class="
          form.late_tolerance_minutes === ''
            ? 'text-n-ruby-11'
            : 'text-n-slate-12'
        "
      >
        <span>
          {{ t('CLINIC_SETTINGS.POLICIES.LATE_TOLERANCE') }}
          <FieldHelp help-key="UNIT.POLICIES" />
        </span>
        <Select
          v-model="form.late_tolerance_minutes"
          class="!w-full [&>select]:w-full"
          :options="minuteOptions"
          :disabled="disabled"
        />
      </label>
      <div class="flex flex-col min-w-0 gap-1">
        <FieldHelpLabel
          :label="t('CLINIC_SETTINGS.POLICIES.MIN_BOOKING_NOTICE')"
          help-key="UNIT.POLICIES"
          for="clinic-unit-min-booking-notice"
        />
        <Input
          id="clinic-unit-min-booking-notice"
          v-model="form.min_booking_notice_minutes"
          type="number"
          min="0"
          :placeholder="t('CLINIC_SETTINGS.NOT_INFORMED')"
          :disabled="disabled"
        />
      </div>
    </section>

    <section class="flex flex-col gap-3">
      <h3 class="text-sm font-semibold text-n-slate-12">
        {{ t('CLINIC_SETTINGS.POLICIES.REQUIRED_FIELDS') }}
        <FieldHelp help-key="UNIT.REQUIRED_FIELDS" />
      </h3>
      <p class="text-xs text-n-slate-11">
        {{ t('CLINIC_SETTINGS.POLICIES.REQUIRED_FIELDS_HINT') }}
      </p>
      <div class="grid grid-cols-2 gap-2 md:grid-cols-4">
        <label
          v-for="field in BOOKING_FIELDS"
          :key="field"
          class="flex items-center gap-2 text-sm text-n-slate-12"
        >
          <Checkbox
            :model-value="form.required_booking_fields.includes(field)"
            :disabled="disabled"
            @update:model-value="checked => toggleBookingField(field, checked)"
          />
          {{ t(`CLINIC_SETTINGS.BOOKING_FIELDS.${field.toUpperCase()}`) }}
        </label>
      </div>
      <ListEditor
        v-model="form.custom_booking_fields"
        :label="t('CLINIC_SETTINGS.POLICIES.CUSTOM_FIELDS')"
        :max="LIMITS.rules"
        :disabled="disabled"
      />
    </section>

    <ListEditor
      v-model="form.critical_rules"
      :label="t('CLINIC_SETTINGS.POLICIES.CRITICAL')"
      :max="LIMITS.rules"
      :disabled="disabled"
    />
    <ListEditor
      v-model="form.specific_rules"
      :label="t('CLINIC_SETTINGS.POLICIES.SPECIFIC')"
      help-key="UNIT.SPECIFIC_RULES"
      :max="LIMITS.rules"
      :disabled="disabled"
    />
    <PolicyList
      v-for="policy in POLICY_LISTS"
      :key="policy.key"
      v-model:state="form[policy.state]"
      v-model:rules="form[policy.rules]"
      :label="t(`CLINIC_SETTINGS.POLICIES.${policy.key}`)"
      help-key="UNIT.POLICIES"
      :disabled="disabled"
    />
    <ListEditor
      v-model="form.patient_guidance"
      :label="t('CLINIC_SETTINGS.POLICIES.PATIENT_GUIDANCE')"
      help-key="UNIT.PATIENT_GUIDANCE"
      :max="LIMITS.rules"
      :disabled="disabled"
    />
  </div>
</template>
