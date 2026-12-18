<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { VINCULO_CLASSES, VINCULO_ICONS } from './constants';

// Link chips in three states (unlinked / linked active / linked inactive).
// Click emits `toggle` with the item id; the parent decides the next state
// (NEXT_VINCULO_STATUS in ./constants has the usual cycle).
const props = defineProps({
  // [{ id, label }]
  items: { type: Array, default: () => [] },
  // { [id]: 'unlinked' | 'linked_active' | 'linked_inactive' }; missing = unlinked
  statuses: { type: Object, default: () => ({}) },
  busyIds: { type: Array, default: () => [] },
  emptyText: { type: String, default: '' },
  // Paints "unlinked" in the negative tone (a gap to notice), besides the X.
  negativeWhenUnlinked: { type: Boolean, default: false },
});

const emit = defineEmits(['toggle']);

const { t } = useI18n();

const statusLabels = computed(() => ({
  unlinked: t('VINCULO_TAGS.UNLINKED'),
  linked_active: t('VINCULO_TAGS.LINKED_ACTIVE'),
  linked_inactive: t('VINCULO_TAGS.LINKED_INACTIVE'),
}));

const statusOf = item => props.statuses[item.id] || 'unlinked';
const isBusy = item => props.busyIds.includes(item.id);

const chipClass = item => {
  const status = statusOf(item);
  if (status === 'unlinked' && props.negativeWhenUnlinked) {
    return VINCULO_CLASSES.negative;
  }
  return VINCULO_CLASSES[status];
};

const ariaLabel = item => {
  const state = isBusy(item)
    ? t('VINCULO_TAGS.SAVING')
    : statusLabels.value[statusOf(item)];
  return `${item.label} — ${state}`;
};
</script>

<template>
  <p v-if="!items.length" class="mb-0 text-sm text-n-slate-11">
    {{ emptyText || t('VINCULO_TAGS.EMPTY') }}
  </p>
  <div v-else class="flex flex-wrap gap-2">
    <button
      v-for="item in items"
      :key="item.id"
      type="button"
      :disabled="isBusy(item)"
      :aria-pressed="statusOf(item) !== 'unlinked'"
      :aria-label="ariaLabel(item)"
      class="inline-flex items-center gap-1.5 rounded-full border border-solid px-3 py-1.5 text-sm font-medium transition-colors disabled:opacity-50 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-n-ring"
      :class="chipClass(item)"
      @click="emit('toggle', item.id)"
    >
      <Icon :icon="VINCULO_ICONS[statusOf(item)]" class="size-3.5" />
      {{ item.label }}
    </button>
  </div>
</template>
