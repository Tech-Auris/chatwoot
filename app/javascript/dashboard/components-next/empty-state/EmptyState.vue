<script setup>
import Icon from 'dashboard/components-next/icon/Icon.vue';

// Light empty state (icon with a ring halo, title, description, optional action).
// EmptyStateLayout.vue stays for the illustrated full-page states.
defineProps({
  title: { type: String, required: true },
  description: { type: String, default: '' },
  icon: { type: [String, Object, Function], default: 'i-lucide-file-question' },
});
</script>

<template>
  <div class="flex flex-col items-center justify-center py-8 px-4 text-center">
    <div class="relative grid place-items-center size-16 mb-2">
      <div
        aria-hidden="true"
        class="absolute -inset-1.5 rounded-full blur-[6px] bg-[radial-gradient(circle,rgb(var(--ring)/.28)_0%,rgb(var(--ring)/.1)_45%,transparent_70%)]"
      />
      <Icon
        :icon="icon"
        class="relative size-8 text-n-brand/70 dark:text-n-brand"
      />
    </div>
    <h3 class="mb-0 text-sm font-medium text-n-slate-12">{{ title }}</h3>
    <p v-if="description" class="mt-0.5 mb-0 text-xs text-n-slate-11 max-w-md">
      {{ description }}
    </p>
    <div v-if="$slots.action" class="mt-3">
      <slot name="action" />
    </div>
  </div>
</template>
