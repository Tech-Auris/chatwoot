<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import FormField from './shared/FormField.vue';
import SegmentedChoice from './shared/SegmentedChoice.vue';
import { useNodeForm } from './shared/useNodeForm';
import { waitDefaults } from './shared/defaults';
import { isWaitAmountInvalid, isWaitTooLong } from './shared/validators';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
});

const emit = defineEmits(['update:modelValue']);

// The panel passes node/flow to every form; this one does not need them.
defineOptions({ inheritAttrs: false });

const { t } = useI18n();

const form = useNodeForm(() => props.modelValue, emit, waitDefaults);

const modeOptions = computed(() => [
  { value: 'duration', label: t('FLOW_BLOCKS.WAIT.MODE_DURATION') },
  { value: 'working_hours', label: t('FLOW_BLOCKS.WAIT.MODE_WORKING_HOURS') },
  { value: 'until_time', label: t('FLOW_BLOCKS.WAIT.MODE_UNTIL_TIME') },
]);

const unitOptions = computed(() => [
  { value: 'minutes', label: t('FLOW_BLOCKS.COMMON.UNITS.MINUTES') },
  { value: 'hours', label: t('FLOW_BLOCKS.COMMON.UNITS.HOURS') },
  { value: 'days', label: t('FLOW_BLOCKS.COMMON.UNITS.DAYS') },
]);

const durationError = computed(() => {
  if (isWaitTooLong(form)) return t('FLOW_BLOCKS.WAIT.TOO_LONG');
  if (isWaitAmountInvalid(form)) return t('FLOW_BLOCKS.WAIT.AMOUNT_INVALID');
  return '';
});

const onAmount = value => {
  form.amount = value === '' ? null : Number(value);
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <FormField :label="t('FLOW_BLOCKS.WAIT.MODE')">
      <SegmentedChoice v-model="form.mode" :options="modeOptions" />
    </FormField>

    <FormField
      v-if="form.mode === 'duration'"
      :label="t('FLOW_BLOCKS.WAIT.DURATION')"
      :error="durationError"
      :hint="t('FLOW_BLOCKS.WAIT.DURATION_HINT')"
    >
      <div class="flex items-center gap-2">
        <Input
          :model-value="form.amount ?? ''"
          type="number"
          size="sm"
          class="w-28"
          data-test="wait-amount"
          :message-type="durationError ? 'error' : 'info'"
          @update:model-value="onAmount"
        />
        <Select v-model="form.unit" :options="unitOptions" />
      </div>
    </FormField>

    <p
      v-else-if="form.mode === 'working_hours'"
      class="mb-0 text-xs text-n-slate-11"
    >
      {{ t('FLOW_BLOCKS.WAIT.WORKING_HOURS_HINT') }}
    </p>

    <template v-else>
      <FormField
        :label="t('FLOW_BLOCKS.WAIT.TIME')"
        :hint="t('FLOW_BLOCKS.WAIT.TIME_HINT')"
      >
        <Input v-model="form.time" type="time" size="sm" class="w-32" />
      </FormField>
      <label class="flex items-center gap-2 text-sm text-n-slate-12">
        <Checkbox v-model="form.weekdays_only" />
        {{ t('FLOW_BLOCKS.WAIT.WEEKDAYS_ONLY') }}
      </label>
    </template>

    <div class="flex flex-col gap-1 p-3 rounded-lg bg-n-alpha-1">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('FLOW_BLOCKS.WAIT.OUTPUTS_TITLE') }}
      </span>
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('FLOW_BLOCKS.WAIT.TIMEOUT_OUTPUT_HINT') }}
      </p>
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('FLOW_BLOCKS.WAIT.REPLIED_OUTPUT_HINT') }}
      </p>
    </div>
  </div>
</template>
