<script setup>
import { computed } from 'vue';
import Input from 'dashboard/components-next/input/Input.vue';
import { formatCents } from '../catalog';
import { onlyDigits } from '../helpers';

// A price in reais typed from the cents up ("30000" → R$ 300,00). The model is the cents.
const props = defineProps({
  id: { type: String, default: '' },
  placeholder: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  ariaLabel: { type: String, default: '' },
});
const cents = defineModel({ type: Number, default: 0 });

const display = computed({
  get: () => (cents.value > 0 ? formatCents(cents.value) : ''),
  set: value => {
    cents.value = Number(onlyDigits(value).slice(0, 9)) || 0;
  },
});
</script>

<template>
  <Input
    :id="props.id"
    v-model="display"
    inputmode="numeric"
    size="sm"
    :aria-label="props.ariaLabel"
    :placeholder="props.placeholder"
    :disabled="props.disabled"
  />
</template>
