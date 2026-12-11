<script setup>
import Switch from 'dashboard/components-next/switch/Switch.vue';

defineProps({
  label: {
    type: String,
    required: true,
  },
  description: {
    type: String,
    default: '',
  },
  disabled: {
    type: Boolean,
    default: false,
  },
});

const modelValue = defineModel({ type: Boolean, default: false });
</script>

<template>
  <div class="flex items-start gap-3 rounded-lg bg-n-alpha-1 p-3">
    <Switch v-model="modelValue" :disabled="disabled" class="mt-0.5" />
    <div class="flex flex-col gap-0.5">
      <span class="text-sm font-medium text-n-slate-12">{{ label }}</span>
      <span v-if="description" class="text-xs text-n-slate-11">
        {{ description }}
      </span>
    </div>
  </div>
</template>
