<script setup>
import { useI18n } from 'vue-i18n';

// Settings form block in the Dashboard SectionCard look (glass card, display
// title, actions on the right). Stacked sections keep 24px between them.
defineProps({
  title: { type: String, required: true },
  description: { type: String, required: true },
  hideContent: { type: Boolean, default: false },
  beta: { type: Boolean, default: false },
});
const { t } = useI18n();
</script>

<template>
  <section
    class="flex flex-col gap-4 p-4 mb-6 rounded-card border bg-white/[.64] border-white/80 dark:bg-white/[.06] dark:border-white/[.13] backdrop-blur-[16px] backdrop-saturate-[1.15] shadow-glass dark:shadow-glass-dark [interpolate-size:allow-keywords]"
  >
    <header
      v-if="
        title ||
        beta ||
        $slots.title ||
        description ||
        $slots.description ||
        $slots.headerActions
      "
      class="flex items-start justify-between gap-3"
    >
      <div class="min-w-0 flex-1">
        <h2
          v-if="title || beta || $slots.title"
          class="mb-0 flex items-center gap-2 font-display text-base font-bold leading-tight text-n-slate-12"
        >
          <slot name="title">{{ title }}</slot>
          <span
            v-if="beta"
            v-tooltip.top="t('GENERAL.BETA_DESCRIPTION')"
            class="inline-flex items-center rounded-full px-2 py-0.5 text-xs font-semibold uppercase leading-none bg-n-iris-3 text-n-iris-11"
          >
            {{ t('GENERAL.BETA') }}
          </span>
        </h2>
        <p
          v-if="description || $slots.description"
          class="mt-1 mb-0 text-sm text-n-slate-11"
        >
          <slot name="description">{{ description }}</slot>
        </p>
      </div>
      <div v-if="$slots.headerActions" class="flex items-center gap-2 shrink-0">
        <slot name="headerActions" />
      </div>
    </header>
    <div
      class="transition-[height] duration-300 ease-in-out text-n-slate-12"
      :class="{
        'overflow-hidden h-0 -mt-4': hideContent,
        'h-auto': !hideContent,
      }"
    >
      <slot />
    </div>
  </section>
</template>
