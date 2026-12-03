<script setup>
import { computed } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';

// "Fluxos | Execuções | Variáveis" of the Fluxos screen, one route each (n8n-like).
const TABS = [
  { key: 'flows_list', label: 'FLOWS.TABS.FLOWS' },
  { key: 'flows_executions', label: 'FLOWS.TABS.EXECUTIONS' },
  { key: 'flows_variables', label: 'FLOWS.TABS.VARIABLES' },
];

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const tabs = computed(() =>
  TABS.map(tab => ({ key: tab.key, label: t(tab.label) }))
);
const activeIndex = computed(() =>
  Math.max(
    TABS.findIndex(tab => tab.key === route.name),
    0
  )
);

const switchTab = ({ key }) => {
  if (key === route.name) return;
  router.push({ name: key, params: { accountId: route.params.accountId } });
};
</script>

<template>
  <div data-test="flows-tabs" class="mt-4">
    <TabBar
      :tabs="tabs"
      :initial-active-tab="activeIndex"
      @tab-changed="switchTab"
    />
  </div>
</template>
