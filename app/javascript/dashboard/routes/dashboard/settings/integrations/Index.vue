<script setup>
import EmptyState from 'dashboard/components-next/empty-state/EmptyState.vue';
import { useStoreGetters, useStore } from 'dashboard/composables/store';
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useBranding } from 'shared/composables/useBranding';
import { picoSearch } from '@scmmishra/pico-search';
import IntegrationItem from './IntegrationItem.vue';
import SettingsLayout from '../SettingsLayout.vue';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';

const store = useStore();
const getters = useStoreGetters();
const { replaceInstallationName } = useBranding();
const { t } = useI18n();

const searchQuery = ref('');
const uiFlags = getters['integrations/getUIFlags'];

const currentAccount = computed(() =>
  getters['accounts/getAccount'].value(getters.getCurrentAccountId.value)
);

const mcpIntegration = computed(() => ({
  id: 'mcp',
  name: t('INTEGRATION_SETTINGS.MCP.HEADER'),
  description: t('INTEGRATION_SETTINGS.MCP.CARD_DESCRIPTION'),
  enabled: !!currentAccount.value.mcp_enabled,
}));

// The MCP card goes right after Webhooks.
const integrationList = computed(() => {
  const apps = getters['integrations/getAppIntegrations'].value;
  const position = apps.findIndex(app => app.id === 'webhook') + 1;
  return [
    ...apps.slice(0, position),
    mcpIntegration.value,
    ...apps.slice(position),
  ];
});

const filteredIntegrationList = computed(() => {
  const query = searchQuery.value.trim();
  if (!query) return integrationList.value;
  return picoSearch(integrationList.value, query, ['name', 'description']);
});

onMounted(() => {
  store.dispatch('integrations/get');
});
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching"
    :loading-message="$t('INTEGRATION_SETTINGS.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="$t('INTEGRATION_SETTINGS.HEADER')"
        :description="
          replaceInstallationName($t('INTEGRATION_SETTINGS.DESCRIPTION'))
        "
        :link-text="$t('INTEGRATION_SETTINGS.LEARN_MORE')"
        :search-placeholder="$t('INTEGRATION_SETTINGS.SEARCH_PLACEHOLDER')"
        feature-name="integrations"
      />
    </template>
    <template #body>
      <div class="flex-grow flex-shrink overflow-auto">
        <EmptyState
          v-if="!filteredIntegrationList.length && searchQuery"
          :title="$t('INTEGRATION_SETTINGS.NO_RESULTS')"
          icon="i-lucide-search-x"
          class="rounded-card border border-n-weak py-12"
        />
        <div
          v-else
          class="grid grid-cols-1 md:grid-cols-2 xl:grid-cols-3 gap-4"
        >
          <IntegrationItem
            v-for="item in filteredIntegrationList"
            :id="item.id"
            :key="item.id"
            :logo="item.logo"
            :name="item.name"
            :description="item.description"
            :enabled="item.enabled"
          />
        </div>
      </div>
    </template>
  </SettingsLayout>
</template>
