<script setup>
import { computed } from 'vue';
import {
  TONES,
  STATUSES,
  TONE_BADGE_CLASSES,
  STATUS_BADGE_CLASSES,
  VARIANT_BADGE_CLASSES,
} from './constants';

// Dashboard pill. Precedence: status > tone > variant.
// Label.vue stays the free-colour conversation label.
const props = defineProps({
  label: { type: [String, Number], default: '' },
  variant: {
    type: String,
    default: 'default',
    validator: value => Object.keys(VARIANT_BADGE_CLASSES).includes(value),
  },
  tone: {
    type: String,
    default: null,
    validator: value => value === null || TONES.includes(value),
  },
  status: {
    type: String,
    default: null,
    validator: value => value === null || STATUSES.includes(value),
  },
});

const colorClass = computed(() => {
  if (props.status) return STATUS_BADGE_CLASSES[props.status];
  if (props.tone) return TONE_BADGE_CLASSES[props.tone];
  return VARIANT_BADGE_CLASSES[props.variant];
});
</script>

<template>
  <span
    class="inline-flex items-center gap-1 rounded-full border px-2.5 py-0.5 text-xs font-semibold leading-5 whitespace-nowrap"
    :class="colorClass"
  >
    <slot>{{ label }}</slot>
  </span>
</template>
