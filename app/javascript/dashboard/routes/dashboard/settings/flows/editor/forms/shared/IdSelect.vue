<script setup>
import { computed } from 'vue';
import SingleSelect from 'dashboard/components-next/filter/inputs/SingleSelect.vue';

// Searchable single select over `{ id, name }` options that keeps only the
// id (or null) in its model.
const props = defineProps({
  options: { type: Array, default: () => [] },
  placeholder: { type: String, default: '' },
  disableDeselect: { type: Boolean, default: false },
});

const selectedId = defineModel({
  type: [String, Number],
  default: null,
});

const selected = computed({
  // SingleSelect wants an object even when nothing is picked.
  get: () => props.options.find(option => option.id === selectedId.value) || {},
  set: option => {
    selectedId.value = option?.id ?? null;
  },
});
</script>

<template>
  <SingleSelect
    v-model="selected"
    :options="options"
    :placeholder="placeholder"
    :disable-deselect="disableDeselect"
    placeholder-icon="i-lucide-chevron-down"
    placeholder-trailing-icon
  />
</template>
