<script setup>
defineProps({
  item: {
    type: Object,
    required: true,
  },
});
</script>

<template>
  <tr class="transition-colors hover:bg-n-blue-3/50">
    <slot :item="item" />
  </tr>
</template>
