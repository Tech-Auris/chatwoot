<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import { FIELD_HELP_KEYS } from 'dashboard/components-next/fieldHelp/fieldHelpKeys';
import BulkHoursPanel from './BulkHoursPanel.vue';
import {
  DEFAULT_CLOSES,
  DEFAULT_OPENS,
  MON_TO_FRI,
  MON_TO_SAT,
  applyHours,
  isRangeValid,
} from '../helpers';

// The unit's week (Domingo … Sábado): a switch per day, its times and note, plus the quick fill
// chips and the bulk panel. `v-model` is the 7 business hours of the draft.
const hours = defineModel({ type: Array, required: true });
const { t } = useI18n();
const isBulkOpen = ref(false);

const fill = (days, opensAt, closesAt, note) => {
  hours.value = applyHours(hours.value, days, opensAt, closesAt, note);
};
const applyBulk = ({ days, opensAt, closesAt, note }) =>
  fill(days, opensAt, closesAt, note);
</script>

<template>
  <div class="flex flex-col gap-3">
    <div
      class="flex flex-wrap items-center gap-2 p-3 border rounded-control border-n-weak bg-n-alpha-1"
    >
      <span class="text-xs text-n-slate-11">
        {{ t('GUIDED_SETUP.UNIT_FORM.QUICK_FILL') }}
      </span>
      <Button
        size="sm"
        variant="outline"
        color="slate"
        :label="t('GUIDED_SETUP.UNIT_FORM.MON_TO_FRI')"
        @click="fill(MON_TO_FRI, DEFAULT_OPENS, DEFAULT_CLOSES)"
      />
      <Button
        size="sm"
        variant="outline"
        color="slate"
        :label="t('GUIDED_SETUP.UNIT_FORM.MON_TO_SAT')"
        @click="fill(MON_TO_SAT, DEFAULT_OPENS, DEFAULT_CLOSES)"
      />
      <BulkHoursPanel
        v-if="isBulkOpen"
        @apply="applyBulk"
        @close="isBulkOpen = false"
      />
      <Button
        v-else
        size="sm"
        variant="outline"
        color="slate"
        icon="i-lucide-calendar-clock"
        :label="t('GUIDED_SETUP.UNIT_FORM.BULK')"
        @click="isBulkOpen = true"
      />
    </div>

    <div class="flex items-center">
      <span class="text-xs text-n-slate-11">
        {{ t('GUIDED_SETUP.UNIT_FORM.NOTE_HINT') }}
      </span>
      <FieldHelp :help-key="FIELD_HELP_KEYS.SETUP.HOURS_NOTE" />
    </div>

    <ul
      class="m-0 p-0 list-none flex flex-col border divide-y rounded-control border-n-weak divide-n-weak"
    >
      <li
        v-for="day in hours"
        :key="day.weekday"
        class="flex flex-wrap items-center gap-3 px-3 py-2"
        :class="{ 'bg-n-alpha-1': !day.active }"
      >
        <Switch
          :id="`guided-setup-day-${day.weekday}`"
          v-model="day.active"
          :aria-label="
            t('GUIDED_SETUP.UNIT_FORM.DAY_OPEN', {
              day: t(`GUIDED_SETUP.WEEKDAYS.LONG.${day.weekday}`),
            })
          "
        />
        <label
          :for="`guided-setup-day-${day.weekday}`"
          class="w-20 text-sm font-medium text-n-slate-12"
        >
          {{ t(`GUIDED_SETUP.WEEKDAYS.LONG.${day.weekday}`) }}
        </label>
        <div v-if="day.active" class="flex flex-wrap items-center flex-1 gap-2">
          <Input
            v-model="day.opens_at"
            type="time"
            size="sm"
            class="w-28"
            :aria-label="t('GUIDED_SETUP.BULK_HOURS.OPENS')"
          />
          <span class="text-xs text-n-slate-11">
            {{ t('GUIDED_SETUP.UNIT_FORM.TO') }}
          </span>
          <Input
            v-model="day.closes_at"
            type="time"
            size="sm"
            class="w-28"
            :message-type="isRangeValid(day) ? 'info' : 'error'"
            :aria-label="t('GUIDED_SETUP.BULK_HOURS.CLOSES')"
          />
          <span v-if="!isRangeValid(day)" class="text-xs text-n-ruby-11">
            {{ t('GUIDED_SETUP.UNIT_FORM.INVALID_RANGE') }}
          </span>
          <Input
            v-model="day.note"
            size="sm"
            class="flex-1 min-w-48"
            :placeholder="t('GUIDED_SETUP.UNIT_FORM.NOTE_PLACEHOLDER')"
          />
        </div>
        <span v-else class="text-xs text-n-slate-11">
          {{ t('GUIDED_SETUP.UNIT_FORM.CLOSED') }}
        </span>
      </li>
    </ul>
  </div>
</template>
