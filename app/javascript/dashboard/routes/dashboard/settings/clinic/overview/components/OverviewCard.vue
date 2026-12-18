<script setup>
// The overview's section card (the Dashboard SectionCard): icon, title, optional help tooltip,
// description and actions on the right.
defineProps({
  icon: { type: String, default: '' },
  title: { type: String, required: true },
  description: { type: String, default: '' },
  help: { type: String, default: '' },
});
</script>

<template>
  <section
    class="flex flex-col gap-3 p-4 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
  >
    <header class="flex items-start justify-between gap-3">
      <div class="flex flex-col min-w-0 gap-0.5">
        <div class="flex items-center gap-2">
          <span
            v-if="icon"
            :class="icon"
            class="size-4 shrink-0 text-n-slate-11"
          />
          <h2 class="text-base font-semibold text-n-slate-12">{{ title }}</h2>
          <span
            v-if="help"
            v-tooltip.top="help"
            class="i-lucide-info size-4 shrink-0 text-n-slate-10"
          />
        </div>
        <p v-if="description" class="text-xs text-n-slate-11">
          {{ description }}
        </p>
      </div>
      <div class="flex items-center gap-2 shrink-0">
        <slot name="actions" />
      </div>
    </header>
    <slot />
  </section>
</template>
