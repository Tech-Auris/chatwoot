<script setup>
import { computed } from 'vue';
import { BAND_CLASSES } from '../../readiness';

// A 0–100 bar colored by the readiness band (red / yellow / green, or neutral for checklist items).
const props = defineProps({
  value: { type: Number, required: true },
  band: { type: String, default: 'neutral' },
  size: { type: String, default: 'md' },
});

const classes = computed(() => [
  BAND_CLASSES[props.band].bar,
  props.size === 'sm' ? 'h-1.5' : 'h-2',
]);
</script>

<template>
  <progress
    :value="value"
    max="100"
    class="block w-full overflow-hidden rounded-full appearance-none bg-n-slate-4 [&::-webkit-progress-bar]:bg-n-slate-4 [&::-webkit-progress-value]:rounded-full [&::-moz-progress-bar]:rounded-full"
    :class="classes"
  />
</template>
