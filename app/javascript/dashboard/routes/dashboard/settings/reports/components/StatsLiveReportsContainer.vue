<script setup>
import { computed, onMounted, ref } from 'vue';
import { OVERVIEW_METRICS } from '../constants';
import { useToggle } from '@vueuse/core';

import MetricCard from './overview/MetricCard.vue';
import { useStore, useMapGetter } from 'dashboard/composables/store';
import { useLiveRefresh } from 'dashboard/composables/useLiveRefresh';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import StatTiles from 'dashboard/components-next/stat-tiles/StatTiles.vue';
import { useI18n } from 'vue-i18n';
const { t } = useI18n();

const uiFlags = useMapGetter('getOverviewUIFlags');
const agentStatus = useMapGetter('agents/getAgentStatus');
const accountConversationMetric = useMapGetter('getAccountConversationMetric');
const store = useStore();

const accounti18nKey = 'OVERVIEW_REPORTS.ACCOUNT_CONVERSATIONS';
const teams = useMapGetter('teams/getTeams');

const teamMenuList = computed(() => {
  return [
    { label: t('OVERVIEW_REPORTS.TEAM_CONVERSATIONS.ALL_TEAMS'), value: null },
    ...teams.value.map(team => ({ label: team.name, value: team.id })),
  ];
});

const METRIC_TILE_STYLE = {
  open: { icon: 'i-lucide-message-circle' },
  unattended: { icon: 'i-lucide-message-circle-warning', tone: 'warning' },
  unassigned: { icon: 'i-lucide-user-round-x', tone: 'warning' },
  pending: { icon: 'i-lucide-clock' },
  online: { icon: 'i-lucide-circle-check', tone: 'success' },
  busy: { icon: 'i-lucide-circle-minus', tone: 'warning' },
  offline: { icon: 'i-lucide-circle-dashed' },
};

const toTiles = (values, i18nPrefix) =>
  Object.keys(values).map(key => ({
    id: key,
    label: t(`${i18nPrefix}.${OVERVIEW_METRICS[key]}`),
    value: values[key],
    icon: 'i-lucide-chart-no-axes-column',
    ...METRIC_TILE_STYLE[key],
  }));

const agentStatusTiles = computed(() =>
  toTiles(agentStatus.value, 'OVERVIEW_REPORTS.AGENT_STATUS')
);
const conversationTiles = computed(() =>
  toTiles(accountConversationMetric.value, accounti18nKey)
);

const selectedTeam = ref(null);
const selectedTeamLabel = computed(() => {
  const team =
    teamMenuList.value.find(
      menuItem => menuItem.value === selectedTeam.value
    ) || {};
  return team.label;
});
const fetchData = () => {
  const params = {};
  if (selectedTeam.value) {
    params.team_id = selectedTeam.value;
  }
  store.dispatch('fetchAccountConversationMetric', params);
};

const { startRefetching } = useLiveRefresh(fetchData);
const [showDropdown, toggleDropdown] = useToggle();

const handleAction = ({ value }) => {
  toggleDropdown(false);
  selectedTeam.value = value;
  fetchData();
};

onMounted(() => {
  fetchData();
  startRefetching();
});
</script>

<template>
  <div class="flex flex-col gap-4">
    <div class="w-full conversation-metric">
      <MetricCard
        :header="t(`${accounti18nKey}.HEADER`)"
        :is-loading="uiFlags.isFetchingAccountConversationMetric"
        :loading-message="t(`${accounti18nKey}.LOADING_MESSAGE`)"
      >
        <template v-if="teams.length" #control>
          <div
            v-on-clickaway="() => toggleDropdown(false)"
            class="relative flex items-center group z-50"
          >
            <Button
              sm
              slate
              faded
              :label="selectedTeamLabel"
              class="capitalize group-hover:bg-n-alpha-2"
              @click="toggleDropdown()"
            />
            <DropdownMenu
              v-if="showDropdown"
              :menu-items="teamMenuList"
              class="mt-1 ltr:right-0 rtl:left-0 xl:ltr:right-0 xl:rtl:left-0 top-full"
              label-class="capitalize"
              @action="handleAction($event)"
            />
          </div>
        </template>
        <StatTiles :tiles="conversationTiles" class="w-full" />
      </MetricCard>
    </div>
    <div class="w-full">
      <MetricCard :header="$t('OVERVIEW_REPORTS.AGENT_STATUS.HEADER')">
        <StatTiles :tiles="agentStatusTiles" :cols="3" class="w-full" />
      </MetricCard>
    </div>
  </div>
</template>
