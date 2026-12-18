<script setup>
import { computed } from 'vue';
import { TONES, TONE_FILL_CLASSES } from '../badge/constants';

const props = defineProps({
  // 0 to 100
  value: { type: Number, default: 0 },
  tone: {
    type: String,
    default: 'info',
    validator: value => TONES.includes(value),
  },
  size: {
    type: String,
    default: 'md',
    validator: value => ['sm', 'md', 'lg'].includes(value),
  },
});

const SIZE_CLASSES = { sm: 'h-1.5', md: 'h-2', lg: 'h-4' };

const clampedValue = computed(() => Math.min(100, Math.max(0, props.value)));
</script>

<template>
  <div
    role="progressbar"
    aria-valuemin="0"
    aria-valuemax="100"
    :aria-valuenow="clampedValue"
    class="relative w-full overflow-hidden rounded-full bg-n-slate-3"
    :class="SIZE_CLASSES[size]"
  >
    <!-- Width is dynamic, same exception as BillingMeter.vue -->
    <div
      class="h-full rounded-full transition-all"
      :class="TONE_FILL_CLASSES[tone]"
      :style="{ width: `${clampedValue}%` }"
    />
  </div>
</template>
