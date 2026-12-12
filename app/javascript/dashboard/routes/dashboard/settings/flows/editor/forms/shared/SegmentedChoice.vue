<script setup>
// A row of mutually exclusive choices (block modes, button/list, text/file).
defineProps({
  options: {
    type: Array,
    required: true,
    validator: options => options.every(option => 'value' in option),
  },
});

const selected = defineModel({ type: [String, Number, Boolean], default: '' });
</script>

<template>
  <div
    class="flex flex-wrap gap-1 p-1 rounded-lg bg-n-alpha-1 w-fit max-w-full"
  >
    <button
      v-for="option in options"
      :key="String(option.value)"
      type="button"
      class="px-2.5 py-1 text-sm rounded-md transition-colors disabled:opacity-50 disabled:cursor-not-allowed"
      :class="
        selected === option.value
          ? 'bg-n-solid-1 text-n-slate-12 shadow-sm'
          : 'text-n-slate-11 hover:text-n-slate-12'
      "
      :disabled="option.disabled"
      :title="option.title || ''"
      :data-test="`choice-${option.value}`"
      @click="selected = option.value"
    >
      {{ option.label }}
    </button>
  </div>
</template>
