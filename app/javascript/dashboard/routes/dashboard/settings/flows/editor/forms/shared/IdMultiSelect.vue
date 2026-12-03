<script setup>
import { computed } from 'vue';
import MultiSelect from 'dashboard/components-next/filter/inputs/MultiSelect.vue';

// Multi select over `{ id, name }` options that keeps only the ids in its
// model, in the order they were picked.
const props = defineProps({
  options: { type: Array, default: () => [] },
});

const selectedIds = defineModel({ type: Array, default: () => [] });

const selected = computed({
  get: () =>
    (selectedIds.value || []).map(
      id => props.options.find(option => option.id === id) || { id, name: id }
    ),
  set: options => {
    selectedIds.value = (options || []).map(option => option.id);
  },
});
</script>

<template>
  <MultiSelect v-model="selected" :options="options" />
</template>
