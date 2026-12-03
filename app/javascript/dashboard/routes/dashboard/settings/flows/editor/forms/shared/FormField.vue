<script setup>
defineProps({
  label: { type: String, default: '' },
  hint: { type: String, default: '' },
  error: { type: String, default: '' },
});
</script>

<template>
  <div class="flex flex-col gap-1.5 min-w-0">
    <div v-if="label || $slots.actions" class="flex items-center gap-2">
      <span class="flex-1 min-w-0 text-sm font-medium text-n-slate-12">
        {{ label }}
      </span>
      <slot name="actions" />
    </div>
    <p
      v-if="error"
      class="mb-0 text-xs text-n-ruby-11"
      data-test="form-field-error"
    >
      {{ error }}
    </p>
    <slot />
    <p v-if="hint" class="mb-0 text-xs text-n-slate-11">{{ hint }}</p>
  </div>
</template>
