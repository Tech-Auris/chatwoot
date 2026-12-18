<script setup>
import BackButton from 'dashboard/components/widgets/BackButton.vue';
import PageHeader from 'dashboard/components-next/page-header/PageHeader.vue';

defineProps({
  headerTitle: {
    required: true,
    type: String,
  },
  headerDescription: {
    type: String,
    default: '',
  },
  hasBackButton: {
    type: Boolean,
    default: false,
  },
});
</script>

<template>
  <PageHeader
    :title="headerTitle"
    :description="headerDescription"
    class="pt-6 pb-5"
  >
    <template v-if="hasBackButton" #back>
      <BackButton compact />
    </template>
    <template v-if="$slots.default" #actions>
      <slot />
    </template>
  </PageHeader>
</template>
