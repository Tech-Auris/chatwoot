<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { messageStamp } from 'shared/helpers/timeHelper';
import { resolveDateFnsLocale } from 'dashboard/helper/dateFnsLocale';
import FlowsAPI from 'dashboard/api/flows';
import Button from 'dashboard/components-next/button/Button.vue';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import {
  EMPTY_FILTERS,
  activeFilterCount,
  buildExecutionParams,
  executionDuration,
  isUnfinished,
  statusLabel,
  statusStyle,
} from './executionHelpers';
import ExecutionFilters from './ExecutionFilters.vue';
import ExecutionDetail from './ExecutionDetail.vue';

// n8n-like "Executions" tab of the flow editor: the runs of this flow on the
// left, the selected one (graph it used + event log) on the right.
const props = defineProps({
  flowId: { type: [Number, String], required: true },
  // A run picked on the Fluxos screen; selected on the first load, even if it is not on the first page.
  initialExecutionId: { type: Number, default: null },
});

const REFRESH_INTERVAL = 10000;

const { t, locale } = useI18n();

const filters = ref({ ...EMPTY_FILTERS });
const executions = ref([]);
const page = ref(1);
const hasMore = ref(false);
const isLoading = ref(false);
const isLoadingMore = ref(false);
const selectedId = ref(null);
const detail = ref(null);
const isLoadingDetail = ref(false);
const isStopping = ref(false);
const isRefreshing = ref(false);

const hasFilters = computed(() => activeFilterCount(filters.value) > 0);

// Each list load gets a ticket, so a slow answer for old filters is dropped.
let listRequest = 0;

const fetchPage = pageNumber =>
  FlowsAPI.getExecutions(
    props.flowId,
    buildExecutionParams(filters.value, pageNumber)
  );

const fetchDetail = async id => {
  isLoadingDetail.value = !detail.value || detail.value.id !== id;
  try {
    const { data } = await FlowsAPI.getExecution(props.flowId, id);
    if (selectedId.value === id) detail.value = data;
  } catch {
    useAlert(t('FLOW_EDITOR.EXECUTIONS.LOAD_ERROR'));
  } finally {
    if (selectedId.value === id) isLoadingDetail.value = false;
  }
};

const select = id => {
  if (selectedId.value === id) return;
  selectedId.value = id;
  detail.value = null;
  if (id) fetchDetail(id);
};

let initialPending = Boolean(props.initialExecutionId);

const load = async () => {
  listRequest += 1;
  const request = listRequest;
  isLoading.value = true;
  try {
    const { data } = await fetchPage(1);
    if (request !== listRequest) return;
    executions.value = data.payload;
    page.value = 1;
    hasMore.value = data.meta.has_more;
    const initialId = initialPending ? props.initialExecutionId : null;
    initialPending = false;
    select(initialId || data.payload[0]?.id || null);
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
    const { data } = await fetchPage(page.value + 1);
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

// Picks up new runs and status changes without losing the pages already
// loaded or the selection. The timer refreshes silently; the button alerts.
const refresh = async ({ manual = false } = {}) => {
  const request = listRequest;
  isRefreshing.value = manual;
  try {
    const { data } = await fetchPage(1);
    if (request !== listRequest) return;
    const fresh = new Set(data.payload.map(execution => execution.id));
    executions.value = [
      ...data.payload,
      ...executions.value.filter(execution => !fresh.has(execution.id)),
    ];
    if (page.value === 1) hasMore.value = data.meta.has_more;
    if (!selectedId.value) select(data.payload[0]?.id || null);
    else if (isUnfinished(detail.value)) fetchDetail(selectedId.value);
  } catch {
    if (manual) useAlert(t('FLOW_EDITOR.EXECUTIONS.LOAD_ERROR'));
  } finally {
    isRefreshing.value = false;
  }
};

const replaceRow = row => {
  executions.value = executions.value.map(execution =>
    execution.id === row.id ? { ...execution, ...row } : execution
  );
};

const stop = async () => {
  const id = selectedId.value;
  isStopping.value = true;
  try {
    const { data } = await FlowsAPI.stopExecution(id);
    replaceRow(data);
    useAlert(t('FLOW_EDITOR.EXECUTIONS.STOP_SUCCESS'));
    await fetchDetail(id);
  } catch (error) {
    useAlert(
      error.response?.data?.error || t('FLOW_EDITOR.EXECUTIONS.STOP_ERROR')
    );
  } finally {
    isStopping.value = false;
  }
};

const dateLocale = computed(() => resolveDateFnsLocale(locale.value));
const startedAt = execution =>
  messageStamp(execution.started_at, 'd MMM, HH:mm:ss', dateLocale.value);

watch(filters, load, { deep: true });

let refreshTimer = null;
onMounted(() => {
  load();
  refreshTimer = setInterval(() => refresh(), REFRESH_INTERVAL);
});
onBeforeUnmount(() => clearInterval(refreshTimer));
</script>

<template>
  <div class="flex flex-1 min-h-0">
    <aside
      class="flex flex-col min-h-0 border-e w-80 shrink-0 border-n-weak bg-n-solid-1"
    >
      <div
        class="flex items-center gap-1 px-4 py-3 border-b border-n-weak shrink-0"
      >
        <h3 class="flex-1 m-0 text-sm font-medium text-n-slate-12">
          {{ t('FLOW_EDITOR.EXECUTIONS.TITLE') }}
        </h3>
        <Button
          ghost
          slate
          xs
          icon="i-lucide-refresh-cw"
          data-test="executions-refresh"
          :aria-label="t('FLOW_EDITOR.EXECUTIONS.REFRESH')"
          :is-loading="isRefreshing"
          @click="refresh({ manual: true })"
        />
        <ExecutionFilters v-model="filters" />
      </div>

      <div
        v-if="isLoading && !executions.length"
        class="flex justify-center py-6"
      >
        <Spinner />
      </div>
      <div
        v-else-if="!executions.length"
        data-test="executions-empty"
        class="flex flex-col items-center gap-1 px-6 py-10 text-center"
      >
        <span class="mb-1 size-6 i-lucide-history text-n-slate-10" />
        <p class="mb-0 text-sm font-medium text-n-slate-12">
          {{ t('FLOW_EDITOR.EXECUTIONS.EMPTY') }}
        </p>
        <p class="mb-0 text-xs text-n-slate-11">
          {{
            hasFilters
              ? t('FLOW_EDITOR.EXECUTIONS.EMPTY_FILTERED')
              : t('FLOW_EDITOR.EXECUTIONS.EMPTY_HINT')
          }}
        </p>
      </div>
      <ul
        v-else
        data-test="executions-list"
        class="flex flex-col flex-1 min-h-0 gap-1 p-2 m-0 overflow-y-auto list-none"
      >
        <li v-for="execution in executions" :key="execution.id">
          <button
            type="button"
            data-test="execution-row"
            class="flex flex-col w-full gap-0.5 px-3 py-2 border-s-4 rounded-md text-start"
            :class="[
              statusStyle(execution.status).border,
              execution.id === selectedId
                ? 'bg-n-alpha-2'
                : 'hover:bg-n-alpha-1',
            ]"
            @click="select(execution.id)"
          >
            <div class="flex items-center min-w-0 gap-1.5">
              <span
                class="flex items-center gap-1 text-xs font-medium shrink-0"
                :class="statusStyle(execution.status).text"
              >
                <span
                  class="size-3.5"
                  :class="statusStyle(execution.status).icon"
                />
                {{ statusLabel(t, execution.status) }}
              </span>
              <span class="flex-1" />
              <span
                v-if="execution.test"
                class="px-1.5 py-0.5 text-xxs font-medium rounded shrink-0 bg-n-amber-3 text-n-amber-11"
              >
                {{ t('FLOW_EDITOR.EXECUTIONS.TEST_BADGE') }}
              </span>
              <span
                v-if="execution.flow_version_number"
                class="text-xs shrink-0 text-n-slate-11"
              >
                {{
                  t('FLOW_EDITOR.EXECUTIONS.VERSION', {
                    number: execution.flow_version_number,
                  })
                }}
              </span>
            </div>
            <span class="text-sm tabular-nums text-n-slate-12">
              {{ startedAt(execution) }}
            </span>
            <div
              class="flex items-center min-w-0 gap-1.5 text-xs text-n-slate-11"
            >
              <span class="shrink-0">
                {{ executionDuration(t, execution) }}
              </span>
              <span class="rounded-full size-1 shrink-0 bg-n-slate-8" />
              <span class="truncate">
                {{
                  execution.contact?.name ||
                  t('FLOW_EDITOR.EXECUTIONS.NO_CONTACT')
                }}
              </span>
              <span v-if="execution.conversation_display_id" class="shrink-0">
                {{ `#${execution.conversation_display_id}` }}
              </span>
            </div>
          </button>
        </li>
        <li v-if="hasMore" class="flex justify-center py-2">
          <Button
            faded
            slate
            xs
            data-test="executions-load-more"
            :label="t('FLOW_EDITOR.EXECUTIONS.LOAD_MORE')"
            :is-loading="isLoadingMore"
            @click="loadMore"
          />
        </li>
      </ul>
    </aside>

    <div v-if="isLoadingDetail" class="flex items-center justify-center flex-1">
      <Spinner />
    </div>
    <ExecutionDetail
      v-else-if="detail"
      :key="detail.id"
      :execution="detail"
      :is-stopping="isStopping"
      @stop="stop"
    />
    <div
      v-else
      class="flex items-center justify-center flex-1 text-sm text-n-slate-11"
    >
      {{ t('FLOW_EDITOR.EXECUTIONS.SELECT_HINT') }}
    </div>
  </div>
</template>
