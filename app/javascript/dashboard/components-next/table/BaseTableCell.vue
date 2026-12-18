<script setup>
defineProps({
  align: {
    type: String,
    default: 'start',
    validator: value => ['start', 'center', 'end'].includes(value),
  },
});
</script>

<template>
  <td
    class="p-4 align-middle text-body-main"
    :class="{
      'text-start': align === 'start',
      'text-center': align === 'center',
      'text-end': align === 'end',
    }"
  >
    <slot />
  </td>
</template>
