<script>
import FeaturePlaceholder from './FeaturePlaceholder.vue';
import EmptyState from 'dashboard/components-next/empty-state/EmptyState.vue';
export default {
  components: { FeaturePlaceholder, EmptyState },
  props: {
    message: {
      type: String,
      required: true,
    },
  },
};
</script>

<template>
  <div class="flex flex-col items-center justify-center h-full">
    <EmptyState icon="i-lucide-messages-square" :title="message" />
    <!-- Cmd bar, keyboard shortcuts placeholder -->
    <FeaturePlaceholder />
  </div>
</template>
