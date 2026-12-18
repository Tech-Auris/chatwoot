<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// Base block of every form screen: glass card with title, optional icon,
// help tooltip, badge and actions.
const props = defineProps({
  title: { type: String, required: true },
  description: { type: String, default: '' },
  // Long explanation shown in a tooltip next to the title.
  help: { type: String, default: '' },
  icon: { type: [String, Object, Function], default: '' },
  tone: {
    type: String,
    default: 'default',
    validator: value => ['default', 'destructive'].includes(value),
  },
  // Renders without the card chrome (nested sub-block).
  nested: { type: Boolean, default: false },
});

const isDestructive = computed(() => props.tone === 'destructive');
</script>

<template>
  <section
    class="space-y-3"
    :class="{
      'p-4 rounded-card border backdrop-blur-[16px] backdrop-saturate-[1.15] shadow-glass dark:shadow-glass-dark':
        !nested,
      'bg-white/[.64] border-white/80 dark:bg-white/[.06] dark:border-white/[.13]':
        !nested && !isDestructive,
      'bg-n-destructive/[0.02] border-n-destructive/30':
        !nested && isDestructive,
    }"
  >
    <header class="flex items-start justify-between gap-3">
      <div class="min-w-0 flex-1">
        <div class="flex items-center gap-2 flex-wrap">
          <Icon
            v-if="icon"
            :icon="icon"
            class="size-4 shrink-0"
            :class="isDestructive ? 'text-n-destructive' : 'text-n-slate-11'"
          />
          <h2
            class="mb-0 font-display text-base font-bold leading-tight"
            :class="isDestructive ? 'text-n-destructive' : 'text-n-slate-12'"
          >
            {{ title }}
          </h2>
          <Icon
            v-if="help"
            v-tooltip.top="help"
            icon="i-lucide-info"
            class="size-4 shrink-0 text-n-slate-11 cursor-help"
            :aria-label="help"
          />
          <slot name="badge" />
        </div>
        <p v-if="description" class="mt-1 mb-0 text-xs text-n-slate-11">
          {{ description }}
        </p>
      </div>
      <div v-if="$slots.actions" class="flex items-center gap-2 shrink-0">
        <div class="flex items-center gap-1">
          <slot name="actions" />
        </div>
      </div>
    </header>
    <div>
      <slot />
    </div>
  </section>
</template>
