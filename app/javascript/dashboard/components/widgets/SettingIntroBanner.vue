<script>
export default {
  props: {
    headerTitle: {
      type: String,
      default: '',
    },
    headerContent: {
      type: String,
      default: '',
    },
  },
};
</script>

<template>
  <div>
    <div class="flex flex-col gap-4 max-w-7xl w-full mx-auto pt-6 pb-0 px-6">
      <h2
        class="mb-0 text-2xl font-display font-semibold leading-tight tracking-[-0.01em] text-n-brand dark:text-n-slate-12 break-words"
      >
        {{ headerTitle }}
      </h2>
      <p v-if="headerContent" class="w-full text-n-slate-11 text-sm -mt-3 mb-0">
        {{ headerContent }}
      </p>
      <slot />
    </div>
  </div>
</template>
