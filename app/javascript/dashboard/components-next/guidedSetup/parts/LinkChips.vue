<script setup>
import { useI18n } from 'vue-i18n';
import { toggle } from '../catalog';

// Chips to link or unlink (the Dashboard's VinculoTags): a linked chip is green with a check; an
// unlinked one is muted. `locked` ids stay linked and can't be toggled (the Particular).
const props = defineProps({
  items: { type: Array, required: true },
  emptyText: { type: String, default: '' },
  locked: { type: Array, default: () => [] },
});
const selected = defineModel({ type: Array, default: () => [] });
const { t } = useI18n();

const isLinked = id => props.locked.includes(id) || selected.value.includes(id);
const onToggle = id => {
  if (!props.locked.includes(id)) selected.value = toggle(selected.value, id);
};
</script>

<template>
  <p v-if="!items.length" class="mb-0 text-xs text-n-slate-11">
    {{ emptyText }}
  </p>
  <div v-else class="flex flex-wrap gap-1.5">
    <button
      v-for="item in items"
      :key="item.id"
      type="button"
      :aria-pressed="isLinked(item.id)"
      :title="
        isLinked(item.id)
          ? t('GUIDED_SETUP.CATALOG.LINKED')
          : t('GUIDED_SETUP.CATALOG.NOT_LINKED')
      "
      class="inline-flex items-center gap-1 px-2.5 py-1 text-xs font-medium border rounded-full transition-colors"
      :class="[
        isLinked(item.id)
          ? 'border-n-success/40 bg-n-success/10 text-n-success'
          : 'border-n-weak text-n-slate-11 hover:bg-n-alpha-1',
        { 'cursor-default': locked.includes(item.id) },
      ]"
      @click="onToggle(item.id)"
    >
      <span
        class="size-3"
        :class="isLinked(item.id) ? 'i-lucide-check' : 'i-lucide-plus'"
      />
      {{ item.label }}
    </button>
  </div>
</template>
