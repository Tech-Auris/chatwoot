<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import FormField from './shared/FormField.vue';
import SegmentedChoice from './shared/SegmentedChoice.vue';
import WeekdayPicker from './shared/WeekdayPicker.vue';
import { useNodeForm } from './shared/useNodeForm';
import { newRange, scheduleDefaults } from './shared/defaults';

const props = defineProps({
  modelValue: { type: Object, default: () => ({}) },
});

const emit = defineEmits(['update:modelValue']);

// The panel passes node/flow to every form; this one does not need them.
defineOptions({ inheritAttrs: false });

const { t } = useI18n();

const form = useNodeForm(
  () => props.modelValue,
  emit,
  () => scheduleDefaults(t)
);

const modeOptions = computed(() => [
  { value: 'ranges', label: t('FLOW_BLOCKS.SCHEDULE.MODE_RANGES') },
  { value: 'inbox_hours', label: t('FLOW_BLOCKS.SCHEDULE.MODE_INBOX_HOURS') },
]);

const rangeError = range => {
  if (!range.days?.length) return t('FLOW_BLOCKS.SCHEDULE.NO_DAYS_ERROR');
  const wholeDay = range.from === '00:00' && range.to === '00:00';
  if (!wholeDay && range.from >= range.to)
    return t('FLOW_BLOCKS.SCHEDULE.TIME_ORDER_ERROR');
  return '';
};

const addRange = () => {
  form.ranges.push(
    newRange(
      t('FLOW_BLOCKS.SCHEDULE.RANGE_NAME_N', { number: form.ranges.length + 1 })
    )
  );
};

const removeRange = index => form.ranges.splice(index, 1);
</script>

<template>
  <div class="flex flex-col gap-5">
    <FormField :label="t('FLOW_BLOCKS.SCHEDULE.MODE')">
      <SegmentedChoice v-model="form.mode" :options="modeOptions" />
    </FormField>

    <template v-if="form.mode === 'ranges'">
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('FLOW_BLOCKS.SCHEDULE.RANGES_HINT') }}
      </p>
      <div
        v-for="(range, index) in form.ranges"
        :key="range.id"
        class="flex flex-col gap-3 p-3 rounded-lg outline outline-1 outline-n-weak"
        data-test="schedule-range"
      >
        <div class="flex items-center gap-2">
          <Input
            v-model="range.name"
            size="sm"
            class="flex-1"
            :placeholder="t('FLOW_BLOCKS.SCHEDULE.RANGE_NAME_PLACEHOLDER')"
          />
          <Button
            type="button"
            icon="i-lucide-trash-2"
            size="xs"
            variant="ghost"
            color="slate"
            :disabled="form.ranges.length <= 1"
            @click="removeRange(index)"
          />
        </div>
        <WeekdayPicker v-model="range.days" />
        <div class="flex items-center gap-2">
          <Input v-model="range.from" type="time" size="sm" class="w-32" />
          <span class="text-sm text-n-slate-11">
            {{ t('FLOW_BLOCKS.SCHEDULE.TO') }}
          </span>
          <Input v-model="range.to" type="time" size="sm" class="w-32" />
        </div>
        <p v-if="rangeError(range)" class="mb-0 text-xs text-n-ruby-11">
          {{ rangeError(range) }}
        </p>
      </div>
      <Button
        type="button"
        icon="i-lucide-plus"
        size="sm"
        variant="faded"
        color="slate"
        class="w-fit"
        :label="t('FLOW_BLOCKS.SCHEDULE.ADD_RANGE')"
        @click="addRange"
      />
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('FLOW_BLOCKS.SCHEDULE.DEFAULT_OUTPUT_HINT') }}
      </p>
    </template>

    <p v-else class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.SCHEDULE.INBOX_HOURS_HINT') }}
    </p>

    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('FLOW_BLOCKS.SCHEDULE.TIMEZONE_HINT') }}
    </p>
  </div>
</template>
