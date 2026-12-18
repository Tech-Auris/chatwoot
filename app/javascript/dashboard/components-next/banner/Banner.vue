<script setup>
import { computed } from 'vue';

const props = defineProps({
  color: {
    type: String,
    default: 'slate',
    validator: value =>
      ['blue', 'ruby', 'amber', 'slate', 'teal'].includes(value),
  },
  actionLabel: {
    type: String,
    default: null,
  },
});

const emit = defineEmits(['action']);

const bannerClass = computed(() => {
  const classMap = {
    slate:
      'bg-n-slate-2 border-n-weak text-n-slate-11 [&_.link]:text-n-slate-11',
    amber:
      'bg-n-warning/5 border-n-warning/30 text-n-amber-11 [&_.link]:text-n-amber-11',
    teal: 'bg-n-success/5 border-n-success/30 text-n-teal-11 [&_.link]:text-n-teal-11',
    ruby: 'bg-n-destructive/5 border-n-destructive/50 text-n-ruby-11 [&_.link]:text-n-ruby-11',
    blue: 'bg-n-blue-3 border-n-ring/30 text-n-blue-11 [&_.link]:text-n-blue-11',
  };

  return classMap[props.color];
});

const buttonClass = computed(() => {
  const classMap = {
    slate: 'bg-n-slate-3 hover:bg-n-slate-4 text-n-slate-12',
    amber: 'bg-n-warning/10 hover:bg-n-warning/15 text-n-amber-11',
    teal: 'bg-n-success/10 hover:bg-n-success/15 text-n-teal-11',
    ruby: 'bg-n-destructive/10 hover:bg-n-destructive/15 text-n-ruby-11',
    blue: 'bg-n-ring/10 hover:bg-n-ring/15 text-n-blue-11',
  };

  return classMap[props.color];
});

const triggerAction = () => {
  emit('action');
};
</script>

<template>
  <div
    class="text-sm rounded-card flex items-center justify-between gap-2 border"
    :class="[
      bannerClass,
      {
        'py-2 px-3': !actionLabel,
        'pl-3 p-2': actionLabel,
      },
    ]"
  >
    <div>
      <slot />
    </div>
    <div>
      <button
        v-if="actionLabel"
        class="px-3 py-1 w-auto grid place-content-center rounded-control font-semibold focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-n-ring"
        :class="buttonClass"
        @click="triggerAction"
      >
        {{ actionLabel }}
      </button>
    </div>
  </div>
</template>
