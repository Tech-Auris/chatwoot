<script setup>
import { ref, watch } from 'vue';

const props = defineProps({
  title: { type: String, required: true },
  isOpen: { type: Boolean, default: false },
});

const isExpanded = ref(props.isOpen);

const toggleAccordion = () => {
  isExpanded.value = !isExpanded.value;
};

watch(
  () => props.isOpen,
  newValue => {
    isExpanded.value = newValue;
  }
);
</script>

<template>
  <div class="border rounded-card border-n-weak bg-n-card/40">
    <button
      class="flex items-center justify-between w-full p-4 text-left rounded-card focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-n-ring"
      @click="toggleAccordion"
    >
      <span
        class="font-display text-base font-bold leading-tight text-n-slate-12"
      >
        {{ title }}
      </span>
      <span
        class="w-5 h-5 transition-transform duration-200 i-lucide-chevron-down"
        :class="{ 'rotate-180': isExpanded }"
      />
    </button>
    <div v-if="isExpanded" class="p-4 pt-0">
      <slot />
    </div>
  </div>
</template>
