<script setup>
import { useI18n } from 'vue-i18n';

// Weekday toggles, Monday first. The model keeps the days as numbers, 0 = Sunday (as the contract).
const days = defineModel({ type: Array, default: () => [] });

const { t } = useI18n();

const WEEK_ORDER = [1, 2, 3, 4, 5, 6, 0];

const toggleDay = day => {
  const current = days.value || [];
  days.value = current.includes(day)
    ? current.filter(item => item !== day)
    : [...current, day].sort((a, b) => a - b);
};
</script>

<template>
  <div class="flex flex-wrap gap-1">
    <button
      v-for="day in WEEK_ORDER"
      :key="day"
      type="button"
      class="px-2 py-1 text-xs rounded-md outline outline-1 transition-colors"
      :class="
        (days || []).includes(day)
          ? 'bg-n-brand text-white outline-n-brand'
          : 'text-n-slate-11 outline-n-weak hover:text-n-slate-12'
      "
      @click="toggleDay(day)"
    >
      {{ t(`FLOW_BLOCKS.SCHEDULE.DAYS.D${day}`) }}
    </button>
  </div>
</template>
