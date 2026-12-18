<script setup>
import { computed } from 'vue';
import BarChart from 'shared/components/charts/BarChart.vue';
const props = defineProps({
  componentData: {
    type: Object,
    default: () => ({}),
  },
});

const prepareData = sourceData => {
  var labels = [];
  var data = [];
  sourceData.forEach(item => {
    labels.push(item[0]);
    data.push(item[1]);
  });
  return {
    labels,
    datasets: [
      {
        type: 'bar',
        backgroundColor: 'rgb(62, 114, 196)',
        borderRadius: 6,
        yAxisID: 'y',
        label: 'Conversations',
        data: data,
      },
    ],
  };
};

const chartData = computed(() => {
  return prepareData(props.componentData.chartData);
});

const { accountsCount, usersCount, inboxesCount, conversationsCount } =
  props.componentData;

const tiles = [
  { label: 'Accounts', value: accountsCount, icon: 'icon-building-4-line' },
  { label: 'Users', value: usersCount, icon: 'icon-user-follow-line' },
  { label: 'Inboxes', value: inboxesCount, icon: 'icon-folder-3-line' },
  {
    label: 'Conversations',
    value: conversationsCount,
    icon: 'icon-message-line',
  },
];
</script>

<template>
  <div class="w-full h-full">
    <header class="main-content__header" role="banner">
      <h1 id="page-title" class="main-content__page-title">
        {{ 'Admin Dashboard' }}
      </h1>
    </header>

    <section class="main-content__body main-content__body--flush">
      <div class="grid grid-cols-2 gap-3 lg:grid-cols-4">
        <div
          v-for="tile in tiles"
          :key="tile.label"
          class="flex items-center gap-3 p-4 border rounded-card border-n-weak bg-n-c3 shadow-card"
        >
          <div
            class="flex items-center justify-center w-10 h-10 rounded-control shrink-0 bg-n-brand/10 text-n-brand"
          >
            <svg width="20" height="20">
              <use :xlink:href="`#${tile.icon}`" />
            </svg>
          </div>
          <div class="min-w-0">
            <p
              class="mb-0 text-xl font-bold tabular-nums truncate text-n-slate-12"
            >
              {{ tile.value }}
            </p>
            <p class="mb-0 text-xs truncate text-n-slate-11">
              {{ tile.label }}
            </p>
          </div>
        </div>
      </div>

      <div
        class="p-6 mt-4 border rounded-card border-n-weak bg-n-c3 shadow-card"
      >
        <h2 class="mb-4 text-base font-semibold font-display text-n-slate-12">
          {{ 'Conversations' }}
        </h2>
        <!-- eslint-disable vue/no-static-inline-styles -->
        <BarChart
          class="w-full"
          :collection="chartData"
          style="max-height: 460px"
        />
      </div>
    </section>
  </div>
</template>
