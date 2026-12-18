<script setup>
import FieldHelp from './FieldHelp.vue';

// A field label with the help icons beside it, for inputs that take their label from outside.
defineProps({
  label: { type: String, required: true },
  helpKey: { type: String, required: true },
  for: { type: String, default: '' },
  withoutAuris: { type: Boolean, default: false },
});
</script>

<template>
  <div class="flex items-center mb-0.5">
    <label :for="$props.for" class="text-heading-3 text-n-slate-12">
      {{ label }}
    </label>
    <FieldHelp :help-key="helpKey" :without-auris="withoutAuris" />
  </div>
</template>
