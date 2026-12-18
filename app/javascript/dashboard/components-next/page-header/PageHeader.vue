<script setup>
// Standard page heading: H1 + optional description, actions and status on the right.
// Optional `back` slot renders above the title (ghost Button "← Destination").
defineProps({
  title: { type: String, required: true },
  description: { type: String, default: '' },
});
</script>

<template>
  <header class="flex flex-col gap-1">
    <div v-if="$slots.back" class="ltr:-ml-2 rtl:-mr-2">
      <slot name="back" />
    </div>
    <div class="flex items-start justify-between gap-4">
      <div class="min-w-0 flex-1">
        <h1
          class="text-2xl font-display font-semibold leading-tight tracking-[-0.01em] truncate text-n-brand dark:text-n-slate-12"
        >
          {{ title }}
        </h1>
        <p v-if="description" class="mt-1 mb-0 text-sm text-n-slate-11">
          {{ description }}
        </p>
      </div>
      <div
        v-if="$slots.actions || $slots.status"
        class="flex items-center gap-3 shrink-0"
      >
        <slot name="actions" />
        <slot name="status" />
      </div>
    </div>
  </header>
</template>
