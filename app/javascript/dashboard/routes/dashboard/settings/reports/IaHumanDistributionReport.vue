<script setup>
import { ref, computed, onMounted } from 'vue';
import { useStore } from 'vuex';
import { useRoute } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { getUnixStartOfDay, getUnixEndOfDay } from 'helpers/DateHelper';
import { DATE_RANGE_TYPES } from 'dashboard/components/ui/DatePicker/helpers/DatePickerHelper';
import { downloadCsvFile } from 'dashboard/helper/downloadHelper';
import WootDatePicker from 'dashboard/components/ui/DatePicker/DatePicker.vue';
import ReportHeader from './components/ReportHeader.vue';
import AgentDistribution from './components/iaHuman/AgentDistribution.vue';
import { humanDuration, percentOf } from './components/iaHuman/helpers';
import IaHumanDistributionReportsAPI from 'dashboard/api/iaHumanDistributionReports';
import Modal from 'dashboard/components/Modal.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const store = useStore();
const route = useRoute();
const { t } = useI18n();

const inboxes = computed(() => store.getters['inboxes/getInboxes']);
const teams = computed(() => store.getters['teams/getTeams']);
const agents = computed(() => store.getters['agents/getAgents']);

const today = new Date();
const customDateRange = ref([today, today]);
const selectedDateRange = ref(DATE_RANGE_TYPES.CUSTOM_RANGE);
const inboxId = ref('');
const dateBasis = ref('transfer');
const reason = ref('');
const teamId = ref('');
const agentId = ref('');
const firstReply = ref('');
// The clicked card: narrows the list, the distribution and the CSV only.
const statusTag = ref('');
const sort = ref('');
const direction = ref('desc');
const activeTab = ref('conversations');

const rows = ref([]);
const totals = ref({
  total: 0,
  assigned_via_team: 0,
  assigned_via_team_offline: 0,
  failed_with_online: 0,
  failed_not_eligible: 0,
  failed_no_online: 0,
});
const distribution = ref({ rows: [], total: {}, hours: [] });
const currentPage = ref(1);
const meta = ref({ current_page: 1, per_page: 50, total_count: 0 });
const loading = ref(false);
const exporting = ref(false);
const error = ref(null);
const hasFetched = ref(false);

const accountId = computed(() => route.params.accountId);

const showLeadsCreated = computed(
  () => totals.value.leads_created !== undefined
);

const conversationUrl = row =>
  `/app/accounts/${accountId.value}/conversations/${row.conversation_id}`;

const fromUnix = computed(() => getUnixStartOfDay(customDateRange.value[0]));
const toUnix = computed(() => getUnixEndOfDay(customDateRange.value[1]));

const filters = computed(() => ({
  from: fromUnix.value,
  to: toUnix.value,
  inboxId: inboxId.value,
  dateBasis: dateBasis.value,
  reason: reason.value,
  teamId: teamId.value,
  agentId: agentId.value,
  firstReply: firstReply.value,
  statusTag: statusTag.value,
  sort: sort.value,
  direction: direction.value,
}));

const onError = e => {
  error.value = e.response?.data?.error || e.response?.statusText || e.message;
};

const fetchDistribution = async () => {
  const { data } = await IaHumanDistributionReportsAPI.fetchDistribution(
    filters.value
  );
  distribution.value = data;
};

const fetchData = async (page = 1) => {
  currentPage.value = page;
  loading.value = true;
  error.value = null;
  try {
    const { data } = await IaHumanDistributionReportsAPI.fetch({
      ...filters.value,
      page,
    });
    rows.value = data.rows || [];
    totals.value = data.totals || totals.value;
    meta.value = data.meta || meta.value;
    if (activeTab.value === 'distribution') await fetchDistribution();
    hasFetched.value = true;
  } catch (e) {
    onError(e);
  } finally {
    loading.value = false;
  }
};

const onDateRangeChange = value => {
  const [startDate, endDate, rangeType] = value;
  customDateRange.value = [startDate, endDate];
  selectedDateRange.value = rangeType || DATE_RANGE_TYPES.CUSTOM_RANGE;
  fetchData();
};

const onFilterChange = () => fetchData();

onMounted(() => {
  store.dispatch('inboxes/get');
  store.dispatch('teams/get');
  store.dispatch('agents/get');
  fetchData();
});

// Cards that filter the list. Only one assignment card at a time; the
// "no human reply" card is the first reply filter, kept in sync with it.
const ASSIGNMENT_CARDS = [
  {
    tag: 'assigned_via_team',
    label: 'VIA_TEAM',
    color: 'text-n-teal-11',
  },
  {
    tag: 'assigned_via_team_offline',
    label: 'VIA_TEAM_OFFLINE',
    color: 'text-n-amber-11',
  },
  {
    tag: 'failed_with_online',
    label: 'FAILED',
    hint: 'FAILED_HINT',
    color: 'text-n-amber-11',
  },
  {
    tag: 'failed_not_eligible',
    label: 'FAILED_NOT_ELIGIBLE',
    hint: 'FAILED_NOT_ELIGIBLE_HINT',
    color: 'text-n-ruby-11',
  },
  {
    tag: 'failed_no_online',
    label: 'FAILED_NO_ONLINE',
    color: 'text-n-ruby-11',
  },
];

const toggleStatusTag = tag => {
  statusTag.value = statusTag.value === tag ? '' : tag;
  fetchData();
};

const unansweredActive = computed(() => firstReply.value === 'unanswered');

const toggleUnanswered = () => {
  firstReply.value = unansweredActive.value ? '' : 'unanswered';
  fetchData();
};

const activeCardLabels = computed(() => {
  const labels = [];
  if (statusTag.value) {
    labels.push(
      t(`IA_HUMAN_DISTRIBUTION_REPORT.CARD_FILTER.${statusTag.value}`)
    );
  }
  if (unansweredActive.value) {
    labels.push(
      t('IA_HUMAN_DISTRIBUTION_REPORT.CARD_FILTER.without_human_reply')
    );
  }
  return labels;
});

const clearCardFilter = () => {
  statusTag.value = '';
  if (unansweredActive.value) firstReply.value = '';
  fetchData();
};

const cardClass = active =>
  active
    ? 'outline-2 outline-n-brand bg-n-blue-2'
    : 'outline-1 outline-n-container bg-n-solid-2 hover:bg-n-alpha-1';

// Server-side sorting, on every page and in the CSV.
const SORTABLE_COLUMNS = [
  { key: 'transfer', label: 'DATETIME' },
  { key: 'lead_created', label: 'LEAD_CREATED' },
  { key: 'conversation', label: 'CONVERSATION' },
  { key: 'inbox', label: 'INBOX' },
  { key: 'team', label: 'TEAM' },
  { key: 'agent', label: 'AGENT' },
];
// "Ativos no time" (a list of names) sits between these two groups and does not sort.
const REPLY_SORTABLE_COLUMNS = [
  { key: 'first_reply', label: 'FIRST_HUMAN_REPLY' },
  { key: 'status', label: 'STATUS' },
];

// With no column clicked the server lists the newest first on the date the
// period filters by.
const activeSort = computed(
  () =>
    sort.value ||
    (dateBasis.value === 'lead_created' ? 'lead_created' : 'transfer')
);

const ariaSort = key => {
  if (activeSort.value !== key) return 'none';
  return direction.value === 'asc' ? 'ascending' : 'descending';
};

const toggleSort = key => {
  if (activeSort.value === key) {
    direction.value = direction.value === 'asc' ? 'desc' : 'asc';
  } else {
    direction.value = 'desc';
  }
  sort.value = key;
  fetchData();
};

const sortIcon = key => {
  if (activeSort.value !== key) return 'i-lucide-arrow-up-down text-n-slate-9';
  return direction.value === 'asc'
    ? 'i-lucide-arrow-up text-n-brand'
    : 'i-lucide-arrow-down text-n-brand';
};

const selectTab = async tab => {
  activeTab.value = tab;
  if (tab !== 'distribution') return;
  loading.value = true;
  try {
    await fetchDistribution();
  } catch (e) {
    onError(e);
  } finally {
    loading.value = false;
  }
};

const onSelectAgent = id => {
  agentId.value = String(id);
  activeTab.value = 'conversations';
  fetchData();
};

const exportCsv = async () => {
  exporting.value = true;
  try {
    if (activeTab.value === 'distribution') {
      const { data } =
        await IaHumanDistributionReportsAPI.exportDistributionCsv(
          filters.value
        );
      downloadCsvFile('ia-humano-distribuicao.csv', data);
    } else {
      const { data } = await IaHumanDistributionReportsAPI.exportCsv(
        filters.value
      );
      downloadCsvFile('ia-humano.csv', data);
    }
  } catch (e) {
    onError(e);
  } finally {
    exporting.value = false;
  }
};

const statusPillClass = tag => {
  switch (tag) {
    case 'assigned_via_team':
      return 'bg-n-teal-3 text-n-teal-12';
    case 'assigned_via_team_offline':
      return 'bg-n-amber-3 text-n-amber-12';
    case 'failed_with_online':
      return 'bg-n-amber-3 text-n-amber-12';
    case 'failed_not_eligible':
    case 'failed_no_online':
      return 'bg-n-ruby-3 text-n-ruby-12';
    default:
      return 'bg-n-alpha-2 text-n-slate-11';
  }
};

const statusIcon = tag => {
  switch (tag) {
    case 'assigned_via_team':
      return '✅';
    case 'assigned_via_team_offline':
      return '🟧';
    case 'failed_with_online':
      return '⚠️';
    case 'failed_not_eligible':
      return '🚫';
    case 'failed_no_online':
      return '🔴';
    default:
      return '•';
  }
};

const pct = n => percentOf(n, totals.value.total);

// Transfers over leads created in the period (lead creation filter only).
const transferRate = computed(() =>
  percentOf(totals.value.total, totals.value.leads_created)
);

// How long an unanswered handover has been waiting so far.
const waitingFor = row =>
  humanDuration((Date.now() - new Date(row.timestamp).getTime()) / 1000);

const ONLINE_VISIBLE_LIMIT = 3;

const visibleOnlineMembers = row =>
  (row.online_team_members || []).slice(0, ONLINE_VISIBLE_LIMIT);

const hasMoreOnline = row =>
  (row.online_team_members?.length || 0) > ONLINE_VISIBLE_LIMIT;

const onlineModalOpen = ref(false);
const onlineModalRow = ref(null);

const openOnlineModal = row => {
  onlineModalRow.value = row;
  onlineModalOpen.value = true;
};

const closeOnlineModal = () => {
  onlineModalOpen.value = false;
  onlineModalRow.value = null;
};
</script>

<template>
  <ReportHeader
    :header-title="$t('IA_HUMAN_DISTRIBUTION_REPORT.HEADER')"
    :header-description="$t('IA_HUMAN_DISTRIBUTION_REPORT.DESCRIPTION')"
  >
    <Button
      :label="$t('IA_HUMAN_DISTRIBUTION_REPORT.EXPORT')"
      icon="i-lucide-download"
      variant="outline"
      color="slate"
      size="sm"
      :is-loading="exporting"
      @click="exportCsv"
    />
  </ReportHeader>

  <div
    class="flex flex-col w-full gap-3 lg:flex-row lg:flex-wrap lg:items-center mb-4"
  >
    <fieldset
      class="flex items-center gap-4 m-0 p-0 border-0 text-sm text-n-slate-12"
    >
      <legend class="sr-only">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DATE_BASIS.LABEL') }}
      </legend>
      <span aria-hidden="true" class="text-n-slate-11">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DATE_BASIS.LABEL') }}
      </span>
      <label
        v-for="basis in ['transfer', 'lead_created']"
        :key="basis"
        class="flex items-center gap-2 cursor-pointer whitespace-nowrap"
      >
        <input
          v-model="dateBasis"
          type="radio"
          name="date-basis"
          :value="basis"
          class="m-0"
          @change="onFilterChange"
        />
        {{
          basis === 'transfer'
            ? $t('IA_HUMAN_DISTRIBUTION_REPORT.DATE_BASIS.TRANSFER')
            : $t('IA_HUMAN_DISTRIBUTION_REPORT.DATE_BASIS.LEAD_CREATED')
        }}
      </label>
    </fieldset>

    <WootDatePicker
      v-model:date-range="customDateRange"
      v-model:range-type="selectedDateRange"
      @date-range-changed="onDateRangeChange"
    />

    <select
      v-model="inboxId"
      class="!mb-0 h-10 bg-n-alpha-black2 outline outline-1 outline-n-weak rounded-lg pl-3 pr-9 text-sm text-n-slate-12 focus:outline-n-brand lg:w-64"
      @change="onFilterChange"
    >
      <option value="">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.ALL_INBOXES') }}
      </option>
      <option v-for="inbox in inboxes" :key="inbox.id" :value="inbox.id">
        {{ inbox.name }}
      </option>
    </select>

    <select
      v-model="reason"
      class="!mb-0 h-10 bg-n-alpha-black2 outline outline-1 outline-n-weak rounded-lg pl-3 pr-9 text-sm text-n-slate-12 focus:outline-n-brand lg:w-56"
      @change="onFilterChange"
    >
      <option value="">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.REASON.ALL') }}
      </option>
      <option value="ai">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.REASON.AI') }}
      </option>
      <option value="schedule">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.REASON.SCHEDULE') }}
      </option>
    </select>

    <select
      v-model="teamId"
      class="!mb-0 h-10 bg-n-alpha-black2 outline outline-1 outline-n-weak rounded-lg pl-3 pr-9 text-sm text-n-slate-12 focus:outline-n-brand lg:w-48"
      @change="onFilterChange"
    >
      <option value="">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.ALL_TEAMS') }}
      </option>
      <option v-for="team in teams" :key="team.id" :value="team.id">
        {{ team.name }}
      </option>
    </select>

    <select
      v-model="agentId"
      class="!mb-0 h-10 bg-n-alpha-black2 outline outline-1 outline-n-weak rounded-lg pl-3 pr-9 text-sm text-n-slate-12 focus:outline-n-brand lg:w-48"
      @change="onFilterChange"
    >
      <option value="">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.ALL_AGENTS') }}
      </option>
      <option value="none">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.NO_AGENT') }}
      </option>
      <option v-for="agent in agents" :key="agent.id" :value="String(agent.id)">
        {{ agent.name }}
      </option>
    </select>

    <select
      v-model="firstReply"
      class="!mb-0 h-10 bg-n-alpha-black2 outline outline-1 outline-n-weak rounded-lg pl-3 pr-9 text-sm text-n-slate-12 focus:outline-n-brand lg:w-48"
      @change="onFilterChange"
    >
      <option value="">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.FIRST_REPLY.ALL') }}
      </option>
      <option value="replied">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.FIRST_REPLY.REPLIED') }}
      </option>
      <option value="unanswered">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.FIRST_REPLY.UNANSWERED') }}
      </option>
    </select>
  </div>

  <div
    v-if="error"
    class="px-4 py-3 mb-4 rounded-lg bg-n-ruby-3 text-n-ruby-12 text-sm"
  >
    {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.ERROR_LOAD', { error }) }}
  </div>

  <div v-if="hasFetched" class="grid grid-cols-2 gap-3 mb-6 md:grid-cols-4">
    <div
      v-if="showLeadsCreated"
      class="px-4 py-3 rounded-card border border-n-weak bg-n-card/40 shadow-card"
    >
      <div class="text-xs text-n-slate-11">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.KPI.LEADS_CREATED') }}
      </div>
      <div class="text-2xl font-bold tabular-nums text-n-slate-12 mt-1">
        {{ totals.leads_created }}
      </div>
    </div>
    <div
      class="px-4 py-3 rounded-card border border-n-weak bg-n-card/40 shadow-card"
    >
      <div class="text-xs text-n-slate-11">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.KPI.TOTAL') }}
      </div>
      <div class="text-2xl font-bold tabular-nums text-n-slate-12 mt-1">
        {{ totals.total }}
        <span v-if="showLeadsCreated" class="text-xs text-n-slate-11 ml-1">{{
          transferRate
        }}</span>
      </div>
    </div>
    <button
      v-for="card in ASSIGNMENT_CARDS"
      :key="card.tag"
      v-tooltip.top="
        card.hint && $t(`IA_HUMAN_DISTRIBUTION_REPORT.KPI.${card.hint}`)
      "
      type="button"
      class="text-left outline rounded-card shadow-card px-4 py-3"
      :class="cardClass(statusTag === card.tag)"
      :aria-pressed="statusTag === card.tag"
      @click="toggleStatusTag(card.tag)"
    >
      <div class="text-xs text-n-slate-11">
        {{ $t(`IA_HUMAN_DISTRIBUTION_REPORT.KPI.${card.label}`) }}
      </div>
      <div class="text-2xl font-bold tabular-nums mt-1" :class="card.color">
        {{ totals[card.tag] }}
        <span class="text-xs text-n-slate-11 ml-1">{{
          pct(totals[card.tag])
        }}</span>
      </div>
    </button>
    <div
      class="px-4 py-3 rounded-card border border-n-weak bg-n-card/40 shadow-card"
    >
      <div class="text-xs text-n-slate-11">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.KPI.AVG_FIRST_HUMAN_REPLY') }}
      </div>
      <div class="text-2xl font-bold tabular-nums text-n-slate-12 mt-1">
        {{
          totals.avg_first_reply_seconds == null
            ? $t('IA_HUMAN_DISTRIBUTION_REPORT.DASH')
            : humanDuration(totals.avg_first_reply_seconds)
        }}
      </div>
    </div>
    <button
      type="button"
      class="text-left outline rounded-card shadow-card px-4 py-3"
      :class="cardClass(unansweredActive)"
      :aria-pressed="unansweredActive"
      @click="toggleUnanswered"
    >
      <div class="text-xs text-n-slate-11">
        {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.KPI.WITHOUT_HUMAN_REPLY') }}
      </div>
      <div class="text-2xl font-bold tabular-nums text-n-ruby-11 mt-1">
        {{ totals.without_human_reply }}
        <span class="text-xs text-n-slate-11 ml-1">{{
          pct(totals.without_human_reply)
        }}</span>
      </div>
    </button>
  </div>

  <div
    v-if="hasFetched && activeCardLabels.length"
    class="inline-flex items-center gap-2 px-3 py-1.5 mb-4 rounded-full bg-n-blue-3 text-n-blue-11 text-sm"
  >
    {{
      $t('IA_HUMAN_DISTRIBUTION_REPORT.FILTER_CHIP', {
        filters: activeCardLabels.join(' + '),
        count: meta.total_count,
      })
    }}
    <button
      type="button"
      class="inline-flex items-center gap-1 hover:underline"
      @click="clearCardFilter"
    >
      <span class="i-lucide-x size-3.5" />
      {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.CLEAR_FILTER') }}
    </button>
  </div>

  <div
    v-if="hasFetched"
    class="flex gap-6 mb-4 border-b border-n-weak text-sm"
    role="tablist"
  >
    <button
      v-for="tab in ['conversations', 'distribution']"
      :key="tab"
      type="button"
      role="tab"
      :aria-selected="activeTab === tab"
      class="pb-2 -mb-px border-b-2"
      :class="
        activeTab === tab
          ? 'border-n-brand text-n-slate-12 font-medium'
          : 'border-transparent text-n-slate-11 hover:text-n-slate-12'
      "
      @click="selectTab(tab)"
    >
      {{
        tab === 'conversations'
          ? $t('IA_HUMAN_DISTRIBUTION_REPORT.TABS.CONVERSATIONS')
          : $t('IA_HUMAN_DISTRIBUTION_REPORT.TABS.DISTRIBUTION')
      }}
    </button>
  </div>

  <AgentDistribution
    v-if="hasFetched && activeTab === 'distribution'"
    :distribution="distribution"
    :loading="loading"
    @select-agent="onSelectAgent"
  />

  <div
    v-if="hasFetched && activeTab === 'conversations'"
    class="overflow-x-auto rounded-card border border-n-weak bg-n-card/40 shadow-card"
  >
    <table class="w-full text-sm">
      <thead class="bg-n-slate-1 text-n-slate-12">
        <tr>
          <th
            v-for="column in SORTABLE_COLUMNS"
            :key="column.key"
            class="text-left px-5 py-3 font-medium text-sm whitespace-nowrap"
            :aria-sort="ariaSort(column.key)"
          >
            <button
              type="button"
              class="inline-flex items-center gap-1"
              @click="toggleSort(column.key)"
            >
              {{ $t(`IA_HUMAN_DISTRIBUTION_REPORT.COLUMNS.${column.label}`) }}
              <span class="size-3.5" :class="sortIcon(column.key)" />
            </button>
          </th>
          <th class="text-left px-5 py-3 font-medium text-sm">
            {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.COLUMNS.ONLINE_TEAM_MEMBERS') }}
          </th>
          <th
            v-for="column in REPLY_SORTABLE_COLUMNS"
            :key="column.key"
            class="text-left px-5 py-3 font-medium text-sm whitespace-nowrap"
            :aria-sort="ariaSort(column.key)"
          >
            <button
              type="button"
              class="inline-flex items-center gap-1"
              @click="toggleSort(column.key)"
            >
              {{ $t(`IA_HUMAN_DISTRIBUTION_REPORT.COLUMNS.${column.label}`) }}
              <span class="size-3.5" :class="sortIcon(column.key)" />
            </button>
          </th>
        </tr>
      </thead>
      <tbody class="divide-y divide-n-slate-2">
        <tr
          v-for="row in rows"
          :key="`${row.timestamp}-${row.conversation_id}`"
          class="text-n-slate-12 hover:bg-n-alpha-1 align-top"
        >
          <td class="px-5 py-3 whitespace-nowrap">
            {{ row.date_label }} {{ row.time_label }}
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            {{
              row.lead_created_label || $t('IA_HUMAN_DISTRIBUTION_REPORT.DASH')
            }}
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            <a
              :href="conversationUrl(row)"
              target="_blank"
              rel="noopener noreferrer"
              class="text-n-brand hover:underline font-mono"
            >
              {{
                $t('IA_HUMAN_DISTRIBUTION_REPORT.HASH_ID', {
                  id: row.conversation_id,
                })
              }}
            </a>
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            {{ row.inbox_name || $t('IA_HUMAN_DISTRIBUTION_REPORT.DASH') }}
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            <span v-if="row.team_name" class="text-n-slate-12">
              {{ row.team_name }}
            </span>
            <span
              v-if="row.reason === 'schedule'"
              class="ltr:ml-2 rtl:mr-2 px-1.5 py-0.5 rounded text-xs bg-n-amber-3 text-n-amber-11"
            >
              {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.REASON.SCHEDULE') }}
            </span>
            <span v-else class="text-n-slate-10">
              {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DASH') }}
            </span>
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            <span v-if="row.agent_name" class="text-n-slate-12">
              {{ row.agent_name }}
            </span>
            <span v-else class="text-n-slate-10">
              {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DASH') }}
            </span>
          </td>
          <td class="px-5 py-3 text-xs text-n-slate-11 whitespace-nowrap">
            <template v-if="row.online_team_members?.length">
              <div
                v-for="(member, idx) in visibleOnlineMembers(row)"
                :key="member.id"
              >
                {{ member.name }}
                <button
                  v-if="
                    idx === visibleOnlineMembers(row).length - 1 &&
                    hasMoreOnline(row)
                  "
                  type="button"
                  class="text-n-brand hover:underline focus:outline-none ml-1"
                  @click="openOnlineModal(row)"
                >
                  {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.MORE_DOTS') }}
                </button>
              </div>
            </template>
            <template v-else>
              {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DASH') }}
            </template>
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            <template v-if="row.first_reply_seconds != null">
              <div class="text-n-slate-12">
                {{ humanDuration(row.first_reply_seconds) }}
              </div>
              <div v-if="row.first_reply_by" class="text-xs text-n-slate-11">
                {{
                  $t('IA_HUMAN_DISTRIBUTION_REPORT.REPLIED_BY', {
                    name: row.first_reply_by,
                  })
                }}
              </div>
            </template>
            <template v-else>
              <div class="text-n-ruby-11">
                {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.NO_HUMAN_REPLY') }}
              </div>
              <div class="text-xs text-n-slate-11">
                {{
                  $t('IA_HUMAN_DISTRIBUTION_REPORT.WAITING_FOR', {
                    time: waitingFor(row),
                  })
                }}
              </div>
            </template>
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            <span
              class="inline-flex items-center gap-1 px-2 py-0.5 rounded-full text-xs"
              :class="statusPillClass(row.status_tag)"
            >
              {{ statusIcon(row.status_tag) }} {{ row.status_text }}
            </span>
          </td>
        </tr>
        <tr v-if="!rows.length && !loading">
          <td colspan="9" class="px-5 py-8 text-center text-n-slate-11">
            {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.EMPTY_STATE') }}
          </td>
        </tr>
        <tr v-if="loading">
          <td colspan="9" class="px-5 py-8 text-center text-n-slate-11">
            {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.LOADING') }}
          </td>
        </tr>
      </tbody>
    </table>
    <div class="px-5 py-3 border-t border-n-slate-2">
      <PaginationFooter
        :current-page="currentPage"
        :total-items="meta.total_count"
        :items-per-page="meta.per_page"
        class="!px-0"
        @update:current-page="fetchData"
      />
    </div>
  </div>

  <Modal v-model:show="onlineModalOpen" :on-close="closeOnlineModal">
    <div class="flex flex-col h-auto overflow-auto">
      <woot-modal-header
        :header-title="
          $t('IA_HUMAN_DISTRIBUTION_REPORT.ONLINE_LIST_HEADER', {
            count: onlineModalRow?.online_team_members?.length || 0,
          })
        "
      />
      <ul class="px-8 py-4 space-y-2 text-sm text-n-slate-12">
        <li
          v-for="member in onlineModalRow?.online_team_members || []"
          :key="member.id"
        >
          {{ member.name }}
        </li>
      </ul>
    </div>
  </Modal>
</template>
