<script setup>
import { computed, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import BaseSettingsHeader from '../../components/BaseSettingsHeader.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import FlowsTabs from './FlowsTabs.vue';

// Same header on the three tabs (Fluxos, Execuções, Variáveis), so the page
// never shifts. "Novo fluxo ▾" works from any tab: it goes to the tab that
// owns what is created, with `?new=<kind>`, and that page opens its dialog.
const TARGETS = {
  flow: 'flows_list',
  folder: 'flows_list',
  variable: 'flows_variables',
};

const { t } = useI18n();
const route = useRoute();
const router = useRouter();

const showNewMenu = ref(false);
const newMenuItems = computed(() => [
  {
    label: t('FLOWS.FOLDERS.NEW'),
    action: 'folder',
    icon: 'i-lucide-folder-plus',
  },
  {
    label: t('FLOWS.VARIABLES.NEW'),
    action: 'variable',
    icon: 'i-lucide-braces',
  },
]);

const create = kind => {
  showNewMenu.value = false;
  const name = TARGETS[kind];
  // Staying on the same tab keeps its query (e.g. the open folder).
  const query = name === route.name ? { ...route.query } : {};
  router.push({
    name,
    params: { accountId: route.params.accountId },
    query: { ...query, new: kind },
  });
};
</script>

<template>
  <div class="flex items-start justify-between w-full gap-4">
    <div class="flex flex-col flex-1 min-w-0">
      <BaseSettingsHeader
        :title="$t('FLOWS.HEADER')"
        :description="$t('FLOWS.DESCRIPTION')"
      />
      <FlowsTabs />
    </div>
    <div
      v-on-clickaway="() => (showNewMenu = false)"
      class="relative flex items-center shrink-0"
    >
      <Button
        :label="$t('FLOWS.ACTIONS.NEW')"
        icon="i-lucide-plus"
        size="sm"
        class="ltr:!rounded-r-none rtl:!rounded-l-none"
        data-test="flows-new"
        @click="create('flow')"
      />
      <Button
        icon="i-lucide-chevron-down"
        size="sm"
        class="ltr:!rounded-l-none rtl:!rounded-r-none border-s border-n-brand/40"
        :title="$t('FLOWS.FOLDERS.NEW_MENU')"
        data-test="flows-new-menu"
        @click="showNewMenu = !showNewMenu"
      />
      <DropdownMenu
        v-if="showNewMenu"
        :menu-items="newMenuItems"
        class="w-48 mt-1 ltr:right-0 rtl:left-0 top-full"
        @action="({ action }) => create(action)"
      />
    </div>
  </div>
</template>
