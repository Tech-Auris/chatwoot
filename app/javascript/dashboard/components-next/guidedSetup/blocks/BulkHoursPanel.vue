<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import {
  DEFAULT_CLOSES,
  DEFAULT_OPENS,
  MON_TO_FRI,
  WEEKDAYS,
  WORK_WEEK_ORDER,
} from '../helpers';

// "Personalizar horário em massa": pick the days, the time and an optional note, and apply them
// at once (`apply` with { days, opensAt, closesAt, note }). Days not picked stay as they are.
const emit = defineEmits(['apply', 'close']);
const { t } = useI18n();

const days = ref([]);
const opensAt = ref(DEFAULT_OPENS);
const closesAt = ref(DEFAULT_CLOSES);
const note = ref('');

const isRangeValid = computed(
  () => !!opensAt.value && !!closesAt.value && opensAt.value < closesAt.value
);
const toggle = day => {
  days.value = days.value.includes(day)
    ? days.value.filter(item => item !== day)
    : [...days.value, day];
};
const apply = () => {
  emit('apply', {
    days: days.value,
    opensAt: opensAt.value,
    closesAt: closesAt.value,
    note: note.value,
  });
  days.value = [];
};
</script>

<template>
  <div
    class="flex flex-col w-full gap-3 p-3 border rounded-control border-n-weak bg-n-solid-1"
    role="group"
    :aria-label="t('GUIDED_SETUP.BULK_HOURS.LABEL')"
  >
    <div class="flex flex-col gap-1.5">
      <p class="mb-0 text-xs font-medium text-n-slate-12">
        {{ t('GUIDED_SETUP.BULK_HOURS.DAYS') }}
      </p>
      <div class="flex flex-wrap gap-1.5">
        <Button
          v-for="day in WORK_WEEK_ORDER"
          :key="day"
          size="sm"
          :variant="days.includes(day) ? 'solid' : 'outline'"
          :color="days.includes(day) ? 'blue' : 'slate'"
          :aria-pressed="days.includes(day)"
          :aria-label="t(`GUIDED_SETUP.WEEKDAYS.LONG.${day}`)"
          :label="t(`GUIDED_SETUP.WEEKDAYS.SHORT.${day}`)"
          class="min-w-12"
          @click="toggle(day)"
        />
        <Button
          size="sm"
          variant="ghost"
          color="slate"
          :label="t('GUIDED_SETUP.BULK_HOURS.MON_TO_FRI')"
          @click="days = [...MON_TO_FRI]"
        />
        <Button
          size="sm"
          variant="ghost"
          color="slate"
          :label="t('GUIDED_SETUP.BULK_HOURS.ALL')"
          @click="days = [...WEEKDAYS]"
        />
      </div>
    </div>
    <div class="flex flex-col gap-1.5">
      <p class="mb-0 text-xs font-medium text-n-slate-12">
        {{ t('GUIDED_SETUP.BULK_HOURS.TIME') }}
      </p>
      <div class="flex flex-wrap items-center gap-2">
        <Input
          v-model="opensAt"
          type="time"
          size="sm"
          class="w-28"
          :aria-label="t('GUIDED_SETUP.BULK_HOURS.OPENS')"
        />
        <span class="text-xs text-n-slate-11">
          {{ t('GUIDED_SETUP.UNIT_FORM.TO') }}
        </span>
        <Input
          v-model="closesAt"
          type="time"
          size="sm"
          class="w-28"
          :aria-label="t('GUIDED_SETUP.BULK_HOURS.CLOSES')"
        />
        <Input
          v-model="note"
          size="sm"
          class="flex-1 min-w-48"
          :placeholder="t('GUIDED_SETUP.BULK_HOURS.NOTE_PLACEHOLDER')"
        />
      </div>
      <p v-if="!isRangeValid" class="mb-0 text-xs text-n-ruby-11">
        {{ t('GUIDED_SETUP.UNIT_FORM.INVALID_RANGE') }}
      </p>
    </div>
    <div class="flex items-center justify-end gap-2">
      <Button
        size="sm"
        variant="ghost"
        color="slate"
        :label="t('GUIDED_SETUP.BULK_HOURS.CLOSE')"
        @click="emit('close')"
      />
      <Button
        size="sm"
        :disabled="!days.length || !isRangeValid"
        :label="
          days.length
            ? t('GUIDED_SETUP.BULK_HOURS.APPLY', days.length)
            : t('GUIDED_SETUP.BULK_HOURS.PICK_DAYS')
        "
        @click="apply"
      />
    </div>
  </div>
</template>
