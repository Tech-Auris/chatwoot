<script setup>
import { ref } from 'vue';
import Button from 'dashboard/components-next/button/Button.vue';
import PlanLock from './PlanLock.vue';

// A button of a Padrão feature. On Free it shows a padlock (never hidden)
// and opens the invitation to the Padrão plan instead of doing the action.
const props = defineProps({
  locked: { type: Boolean, default: false },
  feature: { type: String, required: true },
  label: { type: String, default: '' },
  icon: { type: String, default: '' },
  variant: { type: String, default: 'solid' },
  size: { type: String, default: 'sm' },
  disabled: { type: Boolean, default: false },
});

const emit = defineEmits(['click']);

defineOptions({ inheritAttrs: false });

const inviting = ref(false);
const click = () => {
  if (props.locked) inviting.value = true;
  else emit('click');
};
</script>

<template>
  <Button
    v-bind="$attrs"
    :label="label"
    :icon="locked ? 'i-lucide-lock' : icon"
    :variant="variant"
    :size="size"
    :disabled="disabled"
    :data-locked="locked"
    @click="click"
  />
  <PlanLock v-if="inviting" :feature="feature" @close="inviting = false" />
</template>
