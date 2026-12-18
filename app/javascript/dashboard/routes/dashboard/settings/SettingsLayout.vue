<script setup>
import EmptyState from 'dashboard/components-next/empty-state/EmptyState.vue';
import Skeleton from 'dashboard/components-next/skeleton/Skeleton.vue';

defineProps({
  isLoading: {
    type: Boolean,
    default: false,
  },
  noRecordsFound: {
    type: Boolean,
    default: false,
  },
  loadingMessage: {
    type: String,
    default: '',
  },
  noRecordsMessage: {
    type: String,
    default: '',
  },
});
</script>

<template>
  <!-- Dashboard PageContainer: header, then blocks 24px apart. -->
  <div class="flex flex-col w-full h-full gap-6 font-inter">
    <slot name="header" />
    <!-- Added to render any templates that should be rendered before body -->
    <main>
      <slot name="preBody" />
      <slot v-if="isLoading" name="loading">
        <div
          role="status"
          class="flex flex-col gap-3 p-4 rounded-card border border-n-weak"
        >
          <span class="sr-only">{{ loadingMessage }}</span>
          <Skeleton class="h-5 w-1/3" />
          <Skeleton v-for="row in 4" :key="row" class="h-10 w-full" />
        </div>
      </slot>
      <div
        v-else-if="noRecordsFound"
        class="rounded-card border border-n-weak py-12"
      >
        <EmptyState :title="noRecordsMessage" icon="i-lucide-inbox" />
      </div>
      <slot v-else name="body" />
      <!-- Do not delete the slot below. It is required to render anything that is not defined in the above slots. -->
      <slot />
    </main>
  </div>
</template>
