<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import { messageStamp } from 'shared/helpers/timeHelper';
import { resolveDateFnsLocale } from 'dashboard/helper/dateFnsLocale';
import FlowsAPI from 'dashboard/api/flows';
import SettingsLayout from '../../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Checkbox from 'dashboard/components-next/checkbox/Checkbox.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import {
  BaseTable,
  BaseTableRow,
  BaseTableCell,
} from 'dashboard/components-next/table';
import FlowsHeader from '../components/FlowsHeader.vue';
import ExecutionFilters from '../editor/executions/ExecutionFilters.vue';
import {
  EMPTY_FILTERS,
  buildExecutionParams,
  executionDuration,
  isUnfinished,
  statusLabel,
  statusStyle,
} from '../editor/executions/executionHelpers';

// n8n-like "Execuções" tab of the Fluxos screen: the runs of every flow of the
// account. A row opens the flow editor on that run.
const REFRESH_INTERVAL = 10000;

const { t, locale } = useI18n();
const store = useStore();
const route = useRoute();
const router = useRouter();

const flows = useMapGetter('flows/getFlows');

const filters = ref({ ...EMPTY_FILTERS });
const flowFilter = ref('');
const autoRefresh = ref(true);
const executions = ref([]);
const page = ref(1);
const hasMore = ref(false);
const isLoading = ref(false);
const isLoadingMore = ref(false);
const isStopping = ref(false);
const selected = ref([]);

const flowOptions = computed(() => [
  { value: '', label: t('FLOWS.EXECUTIONS.ALL_FLOWS') },
  ...flows.value.map(flow => ({ value: String(flow.id), label: flow.name })),
]);

const params = pageNumber => {
  const query = buildExecutionParams(filters.value, pageNumber);
  if (flowFilter.value) query.flow_id = flowFilter.value;
  return query;
};

// Each list load gets a ticket, so a slow answer for old filters is dropped.
let listRequest = 0;

const load = async () => {
  listRequest += 1;
  const request = listRequest;
  isLoading.value = true;
  try {
    const { data } = await FlowsAPI.getAccountExecutions(params(1));
    if (request !== listRequest) return;
    executions.value = data.payload;
    page.value = 1;
    hasMore.value = data.meta.has_more;
    selected.value = [];
  } catch {
    useAlert(t('FLOW_EDITOR.EXECUTIONS.LOAD_ERROR'));
  } finally {
    if (request === listRequest) isLoading.value = false;
  }
};

const loadMore = async () => {
  const request = listRequest;
  isLoadingMore.value = true;
  try {
    const { data } = await FlowsAPI.getAccountExecutions(
      params(page.value + 1)
    );
    if (request !== listRequest) return;
    const known = new Set(executions.value.map(execution => execution.id));
    executions.value = [
      ...executions.value,
      ...data.payload.filter(execution => !known.has(execution.id)),
    ];
    page.value += 1;
    hasMore.value = data.meta.has_more;
  } catch {
    useAlert(t('FLOW_EDITOR.EXECUTIONS.LOAD_ERROR'));
  } finally {
    isLoadingMore.value = false;
  }
};

// Picks up new runs and status changes, keeping the pages already loaded.
const refresh = async () => {
  const request = listRequest;
  try {
    const { data } = await FlowsAPI.getAccountExecutions(params(1));
    if (request !== listRequest) return;
    const fresh = new Set(data.payload.map(execution => execution.id));
    executions.value = [
      ...data.payload,
      ...executions.value.filter(execution => !fresh.has(execution.id)),
    ];
    if (page.value === 1) hasMore.value = data.meta.has_more;
  } catch {
    // The next tick tries again.
  }
};

const stoppableIds = computed(() =>
  executions.value.filter(isUnfinished).map(execution => execution.id)
);
// Any row can be selected (like n8n); "Parar" only acts on the selected runs still going.
const allSelected = computed(
  () =>
    executions.value.length > 0 &&
    executions.value.every(execution => selected.value.includes(execution.id))
);
const selectedStoppable = computed(() =>
  selected.value.filter(id => stoppableIds.value.includes(id))
);
const toggleAll = checked => {
  selected.value = checked
    ? executions.value.map(execution => execution.id)
    : [];
};
const toggleOne = (id, checked) => {
  selected.value = checked
    ? [...selected.value, id]
    : selected.value.filter(item => item !== id);
};

const replaceRow = row => {
  executions.value = executions.value.map(execution =>
    execution.id === row.id ? { ...execution, ...row } : execution
  );
};

const stop = async ids => {
  isStopping.value = true;
  const results = await Promise.allSettled(
    ids.map(id => FlowsAPI.stopExecution(id))
  );
  results.forEach(result => {
    if (result.status === 'fulfilled') replaceRow(result.value.data);
  });
  const stopped = results.filter(r => r.status === 'fulfilled').length;
  useAlert(
    stopped === ids.length
      ? t('FLOWS.EXECUTIONS.STOPPED', { count: stopped }, stopped)
      : t('FLOW_EDITOR.EXECUTIONS.STOP_ERROR')
  );
  selected.value = selected.value.filter(id => !ids.includes(id));
  isStopping.value = false;
};

// "Parar todas": the selected runs still going, or every unfinished one listed.
const stopAll = () =>
  stop(selected.value.length ? selectedStoppable.value : stoppableIds.value);

const openExecution = execution => {
  router.push({
    name: 'flows_edit',
    params: { accountId: route.params.accountId, flowId: execution.flow_id },
    query: { tab: 'executions', execution: execution.id },
  });
};

const dateLocale = computed(() => resolveDateFnsLocale(locale.value));
const startedAt = execution =>
  messageStamp(execution.started_at, 'd MMM, HH:mm:ss', dateLocale.value);

const tableHeaders = computed(() => [
  '',
  t('FLOWS.EXECUTIONS.TABLE.FLOW'),
  t('FLOWS.EXECUTIONS.TABLE.STATUS'),
  t('FLOWS.EXECUTIONS.TABLE.STARTED'),
  t('FLOWS.EXECUTIONS.TABLE.RUN_TIME'),
  t('FLOWS.EXECUTIONS.TABLE.ID'),
  '',
]);

watch([filters, flowFilter], load, { deep: true });

let refreshTimer = null;
const startTimer = () => {
  clearInterval(refreshTimer);
  if (autoRefresh.value)
    refreshTimer = setInterval(() => refresh(), REFRESH_INTERVAL);
};
watch(autoRefresh, startTimer);

onMounted(() => {
  store.dispatch('flows/get');
  load();
  startTimer();
});
onBeforeUnmount(() => clearInterval(refreshTimer));
</script>

<template>
  <SettingsLayout>
    <template #header>
      <FlowsHeader />
      <div class="flex items-center justify-between w-full gap-3 mt-4">
        <label
          class="flex items-center gap-2 text-sm cursor-pointer text-n-slate-12"
        >
          <Checkbox v-model="autoRefresh" data-test="executions-auto-refresh" />
          {{ $t('FLOWS.EXECUTIONS.AUTO_REFRESH') }}
        </label>
        <div class="flex items-center gap-2 shrink-0">
          <Button
            ghost
            slate
            sm
            :label="
              selected.length
                ? $t(
                    'FLOWS.EXECUTIONS.STOP_SELECTED',
                    { count: selectedStoppable.length },
                    selectedStoppable.length
                  )
                : $t('FLOWS.EXECUTIONS.STOP_ALL')
            "
            :disabled="
              selected.length ? !selectedStoppable.length : !stoppableIds.length
            "
            :is-loading="isStopping"
            data-test="executions-stop-all"
            @click="stopAll"
          />
          <Select
            v-model="flowFilter"
            :options="flowOptions"
            data-test="executions-flow-filter"
          />
          <ExecutionFilters v-model="filters" />
        </div>
      </div>
    </template>
    <template #body>
      <div
        v-if="isLoading && !executions.length"
        class="flex justify-center py-6"
      >
        <Spinner />
      </div>
      <BaseTable
        v-else
        :headers="tableHeaders"
        :items="executions"
        :no-data-message="$t('FLOWS.EXECUTIONS.EMPTY')"
      >
        <template #header-0>
          <Checkbox
            :model-value="allSelected"
            :indeterminate="selected.length > 0 && !allSelected"
            :disabled="!executions.length"
            @update:model-value="toggleAll"
          />
        </template>
        <template #row="{ items }">
          <BaseTableRow
            v-for="execution in items"
            :key="execution.id"
            :item="execution"
            data-test="account-execution-row"
            class="cursor-pointer hover:bg-n-alpha-1"
            @click="openExecution(execution)"
          >
            <BaseTableCell @click.stop>
              <Checkbox
                :model-value="selected.includes(execution.id)"
                @update:model-value="value => toggleOne(execution.id, value)"
              />
            </BaseTableCell>
            <BaseTableCell class="max-w-0 w-full">
              <div class="flex items-center min-w-0 gap-2">
                <span class="truncate text-body-main text-n-slate-12">
                  {{ execution.flow_name }}
                </span>
                <span
                  v-if="execution.test"
                  class="px-1.5 py-0.5 text-xxs font-medium rounded shrink-0 bg-n-amber-3 text-n-amber-11"
                >
                  {{ $t('FLOW_EDITOR.EXECUTIONS.TEST_BADGE') }}
                </span>
              </div>
            </BaseTableCell>
            <BaseTableCell>
              <span
                class="flex items-center gap-1 text-sm whitespace-nowrap"
                :class="statusStyle(execution.status).text"
              >
                <span
                  class="size-3.5"
                  :class="statusStyle(execution.status).icon"
                />
                {{ statusLabel(t, execution.status) }}
              </span>
            </BaseTableCell>
            <BaseTableCell>
              <span class="text-sm tabular-nums whitespace-nowrap">
                {{ startedAt(execution) }}
              </span>
            </BaseTableCell>
            <BaseTableCell>
              <span class="text-sm whitespace-nowrap">
                {{ executionDuration(t, execution) }}
              </span>
            </BaseTableCell>
            <BaseTableCell>
              <span class="text-sm tabular-nums">{{ execution.id }}</span>
            </BaseTableCell>
            <BaseTableCell @click.stop>
              <Button
                v-if="isUnfinished(execution)"
                link
                slate
                xs
                :label="$t('FLOW_EDITOR.EXECUTIONS.STOP')"
                :disabled="isStopping"
                @click="stop([execution.id])"
              />
            </BaseTableCell>
          </BaseTableRow>
        </template>
      </BaseTable>
      <div v-if="hasMore" class="flex justify-center py-4">
        <Button
          faded
          slate
          sm
          :label="$t('FLOW_EDITOR.EXECUTIONS.LOAD_MORE')"
          :is-loading="isLoadingMore"
          @click="loadMore"
        />
      </div>
    </template>
  </SettingsLayout>
</template>
