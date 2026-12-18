<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  useErpCatalog,
  erpLinkCount,
} from 'dashboard/composables/useErpCatalog';
import Switch from 'dashboard/components-next/switch/Switch.vue';

// "Vinculados ao <ERP>: X de Y" over the active records of a list, with the "Sem vínculo"
// filter. Insurers pass two groups (insurers and plans), each with its label. Shows only with
// an ERP connected.
const props = defineProps({
  // [{ label?, records }]
  groups: { type: Array, required: true },
});

const unlinkedOnly = defineModel({ type: Boolean, default: false });

const { t } = useI18n();
const { erpName, isConnected } = useErpCatalog();

const counts = computed(() =>
  props.groups.map(group => ({
    label: group.label,
    ...erpLinkCount(group.records),
  }))
);
const text = computed(() => {
  if (counts.value.length === 1 && !counts.value[0].label) {
    return t('CLINIC_SETTINGS.ERP_LINK.SUMMARY', {
      erp: erpName.value,
      ...counts.value[0],
    });
  }
  return t('CLINIC_SETTINGS.ERP_LINK.SUMMARY_GROUPS', {
    erp: erpName.value,
    groups: counts.value
      .map(count => t('CLINIC_SETTINGS.ERP_LINK.SUMMARY_GROUP', count))
      .join(' · '),
  });
});
const missing = computed(() =>
  counts.value.some(count => count.linked < count.total)
);
</script>

<template>
  <div
    v-if="isConnected"
    class="flex flex-wrap items-center justify-between gap-3 px-3 py-2 rounded-lg bg-n-alpha-1"
  >
    <span
      class="text-sm"
      :class="missing ? 'text-n-amber-11' : 'text-n-slate-12'"
    >
      {{ text }}
    </span>
    <label class="flex items-center gap-2 text-sm text-n-slate-12">
      <Switch v-model="unlinkedOnly" />
      {{ t('CLINIC_SETTINGS.ERP_LINK.UNLINKED_FILTER') }}
    </label>
  </div>
</template>
