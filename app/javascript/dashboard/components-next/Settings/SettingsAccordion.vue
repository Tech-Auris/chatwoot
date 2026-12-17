<script setup>
import { useToggle } from '@vueuse/core';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// Collapsible settings block in the Dashboard SectionCard look.
const props = defineProps({
  title: {
    type: String,
    required: true,
  },
  defaultOpen: {
    type: Boolean,
    default: true,
  },
});

const [isOpen, toggle] = useToggle(props.defaultOpen);
</script>

<template>
  <section
    class="w-full p-4 rounded-card border bg-white/[.64] border-white/80 dark:bg-white/[.06] dark:border-white/[.13] backdrop-blur-[16px] backdrop-saturate-[1.15] shadow-glass dark:shadow-glass-dark"
  >
    <button
      type="button"
      class="flex items-center justify-between w-full gap-3 p-0 text-start bg-transparent border-0 cursor-pointer"
      :aria-expanded="isOpen"
      @click="toggle()"
    >
      <span
        class="font-display text-base font-bold leading-tight text-n-slate-12"
      >
        {{ title }}
      </span>
      <Icon
        icon="i-lucide-chevron-down"
        class="size-4 shrink-0 text-n-slate-11 transition-transform"
        :class="{ 'rotate-180': isOpen }"
      />
    </button>
    <div v-if="isOpen" class="w-full space-y-4 pt-4">
      <slot />
    </div>
  </section>
</template>
