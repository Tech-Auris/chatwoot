<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { STATUSES, STATUS_BADGE_CLASSES } from '../badge/constants';

// Clickable Active/Inactive pill for list rows (replaces badge + switch).
// Active is the brand "vinculo" blue, not the health green.
const props = defineProps({
  disabled: { type: Boolean, default: false },
  activeLabel: { type: String, default: '' },
  inactiveLabel: { type: String, default: '' },
  // Colour + default label of the "off" state (e.g. paused).
  inactiveStatus: {
    type: String,
    default: 'inactive',
    validator: value => STATUSES.includes(value),
  },
});

const emit = defineEmits(['toggle']);

const active = defineModel({ type: Boolean, default: false });

const { t } = useI18n();

const statusLabels = computed(() => ({
  active: t('STATUS_BADGE.ACTIVE'),
  paused: t('STATUS_BADGE.PAUSED'),
  off: t('STATUS_BADGE.OFF'),
  inactive: t('STATUS_BADGE.INACTIVE'),
  archived: t('STATUS_BADGE.ARCHIVED'),
}));

const label = computed(() => {
  if (active.value) return props.activeLabel || statusLabels.value.active;
  return props.inactiveLabel || statusLabels.value[props.inactiveStatus];
});

const onClick = () => {
  if (props.disabled) return;
  active.value = !active.value;
  emit('toggle', active.value);
};
</script>

<template>
  <button
    type="button"
    :disabled="disabled"
    :aria-pressed="active"
    :aria-label="t('STATUS_BADGE.TOGGLE_ARIA', { status: label })"
    class="inline-flex items-center rounded-full px-2.5 py-0.5 text-xs font-medium transition-opacity hover:opacity-80 ring-offset-n-surface-1 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-n-ring focus-visible:ring-offset-2"
    :class="[
      active
        ? 'bg-n-vinculo text-n-vinculo-fg'
        : STATUS_BADGE_CLASSES[inactiveStatus],
      disabled ? 'opacity-60 cursor-not-allowed' : 'cursor-pointer',
    ]"
    @click.stop="onClick"
  >
    {{ label }}
  </button>
</template>
