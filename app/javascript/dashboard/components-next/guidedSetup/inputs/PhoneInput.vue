<script setup>
import { computed } from 'vue';
import Input from 'dashboard/components-next/input/Input.vue';
import { formatPhone, onlyDigits } from '../helpers';

// A Brazilian phone: keeps only the digits (up to 11) and shows (11) 3456-7890 / (11) 98877-6655.
const props = defineProps({
  id: { type: String, default: '' },
  placeholder: { type: String, default: '' },
});
const digits = defineModel({ type: String, default: '' });

const display = computed({
  get: () => formatPhone(digits.value),
  set: value => {
    digits.value = onlyDigits(value).slice(0, 11);
  },
});
</script>

<template>
  <Input
    :id="props.id"
    v-model="display"
    type="tel"
    inputmode="tel"
    :placeholder="placeholder"
  />
</template>
