<script>
export default {
  props: {
    headerTitle: { type: String, default: '' },
    headerContent: { type: String, default: '' },
  },
};
</script>

<template>
  <div class="flex flex-col gap-1 w-full items-start mb-6">
    <h2
      class="mb-0 text-2xl font-display font-semibold leading-tight tracking-[-0.01em] text-n-brand dark:text-n-slate-12 break-words"
    >
      {{ headerTitle }}
    </h2>
    <p
      v-dompurify-html="headerContent"
      class="mb-0 text-sm w-full text-n-slate-11"
    />
  </div>
</template>
