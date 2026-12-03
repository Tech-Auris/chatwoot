<script setup>
import { computed, onMounted, onUnmounted, ref, watch } from 'vue';
import { useI18n, I18nT } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import HomeAPI from 'dashboard/api/home';
import { ORIGEM_NONE_TOKEN } from 'dashboard/helper/origemOptions';
import HomeTodayCards from './components/HomeTodayCards.vue';
import HomeFilters from './components/HomeFilters.vue';
import MetricSparkCard from './components/MetricSparkCard.vue';
import camelcaseKeys from 'camelcase-keys';
import FunnelChart from 'dashboard/routes/dashboard/funnel/components/FunnelChart.vue';
import FunnelDrilldownDialog from 'dashboard/routes/dashboard/funnel/components/FunnelDrilldownDialog.vue';
import PieCard from './components/PieCard.vue';
import StatCard from './components/StatCard.vue';
import HomeDrilldownDialog from './components/HomeDrilldownDialog.vue';
import HomeWaitingDialog from './components/HomeWaitingDialog.vue';
import HomeFollowUpDialog from './components/HomeFollowUpDialog.vue';
import HomeSection from './components/HomeSection.vue';
import { formatDuration, variation } from './homeFormatters';
import { useHomeSections } from './useHomeSections';

// Every open page recomputes the cards, so the refresh is slow and spread out:
// attendants who opened the page together do not hit the database together.
const REFRESH_EVERY = 5 * 60 * 1000;
const REFRESH_JITTER = 30 * 1000;

const { t } = useI18n();
const currentUser = useMapGetter('getCurrentUser');
const currentRole = useMapGetter('getCurrentRole');

const period = ref('7d');
const customFrom = ref('');
const customTo = ref('');
const origem = ref('');
const inboxIds = ref([]);

// The top of the page (greeting, today cards, caixas): it ignores the filters.
const summary = ref(null);
const { sections, metrics, loadSection, loadSections, sectionStatus } =
  useHomeSections(params => HomeAPI.section(params));
const waitingDialog = ref(null);
const followUpDialog = ref(null);
const cardDialog = ref(null);
const drilldownDialog = ref(null);
// The period of the numbers on screen, for the funnel drill-down.
const loadedRange = ref(null);
const loadError = ref(false);

const startOfDay = date => {
  const day = new Date(date);
  day.setHours(0, 0, 0, 0);
  return day;
};
const daysAgo = days => {
  const day = startOfDay(new Date());
  day.setDate(day.getDate() - days);
  return day;
};
const unix = date => Math.floor(date.getTime() / 1000);

// "Mês" is the last 30 days, so it always draws 4 or 5 full weeks. Read at
// each fetch, so the periodic refresh always ends at "now".
const currentRange = () => {
  const now = new Date();
  if (period.value === 'custom' && customFrom.value && customTo.value) {
    const until = startOfDay(`${customTo.value}T00:00:00`);
    until.setDate(until.getDate() + 1);
    return {
      since: unix(startOfDay(`${customFrom.value}T00:00:00`)),
      until: unix(until),
    };
  }
  const back = { today: 0, '7d': 6, month: 29 }[period.value] ?? 6;
  return { since: unix(daysAgo(back)), until: unix(now) };
};

const fetchSummary = async () => {
  try {
    const { data: payload } = await HomeAPI.get();
    summary.value = payload;
    loadError.value = false;
  } catch {
    loadError.value = true;
  }
};

const currentFilters = () => ({
  ...currentRange(),
  origem: origem.value,
  inboxIds: inboxIds.value,
});

const reloadSections = options => {
  const filters = currentFilters();
  loadedRange.value = { since: filters.since, until: filters.until };
  loadSections(filters, options);
};

const retrySection = name => loadSection(name, currentFilters());

watch([period, customFrom, customTo, origem, inboxIds], () => reloadSections());

let refreshTimer;
const scheduleRefresh = () => {
  refreshTimer = setTimeout(
    () => {
      if (!document.hidden) {
        fetchSummary();
        reloadSections({ silent: true });
      }
      scheduleRefresh();
    },
    REFRESH_EVERY + Math.random() * REFRESH_JITTER
  );
};
onMounted(() => {
  fetchSummary();
  reloadSections();
  scheduleRefresh();
});
onUnmounted(() => clearTimeout(refreshTimer));

const firstName = computed(() => (currentUser.value?.name || '').split(' ')[0]);

const greeting = computed(() => {
  const hour = new Date().getHours();
  let key = 'EVENING';
  if (hour < 12) key = 'MORNING';
  else if (hour < 18) key = 'AFTERNOON';
  return t(`HOME_OVERVIEW.GREETING.${key}`, { name: firstName.value });
});

const today = computed(() => summary.value?.today);
const dataFrom = computed(() =>
  (summary.value?.available_inboxes || []).map(inbox => inbox.name).join(', ')
);

// Same order as the approved mockup.
const counterCards = computed(() => [
  { key: 'leads', section: 'leads', title: t('HOME_OVERVIEW.METRICS.LEADS') },
  {
    key: 'appointments',
    section: 'appointments',
    title: t('HOME_OVERVIEW.METRICS.APPOINTMENTS'),
  },
  {
    key: 'off_hours_leads',
    section: 'leads',
    title: t('HOME_OVERVIEW.METRICS.OFF_HOURS_LEADS'),
    info: t('HOME_OVERVIEW.METRICS.OFF_HOURS_INFO'),
  },
  {
    key: 'off_hours_appointments',
    section: 'appointments',
    title: t('HOME_OVERVIEW.METRICS.OFF_HOURS_APPOINTMENTS'),
    info: t('HOME_OVERVIEW.METRICS.OFF_HOURS_APPOINTMENTS_INFO'),
  },
  {
    key: 'follow_up_leads',
    section: 'follow_up',
    title: t('HOME_OVERVIEW.METRICS.FOLLOW_UP_LEADS'),
  },
  {
    key: 'after_follow_up',
    section: 'appointments',
    title: t('HOME_OVERVIEW.METRICS.AFTER_FOLLOW_UP'),
  },
  {
    key: 'no_shows',
    section: 'outcomes',
    title: t('HOME_OVERVIEW.METRICS.NO_SHOWS'),
    lowerIsBetter: true,
  },
  {
    key: 'attendances',
    section: 'outcomes',
    title: t('HOME_OVERVIEW.METRICS.ATTENDANCES'),
  },
]);

const responseTime = computed(() => metrics.value.response_time);
const responseDelta = computed(() =>
  variation(responseTime.value.p90, responseTime.value.previous)
);
const responseDetail = computed(() =>
  [
    t('HOME_OVERVIEW.METRICS.RESPONSE_TIME_SPLIT', {
      ai: formatDuration(responseTime.value.ai_p90),
      team: formatDuration(responseTime.value.team_p90),
    }),
    t('HOME_OVERVIEW.METRICS.RESPONSE_TIME_ANSWERED', {
      count: responseTime.value.answered,
    }),
  ].join('\n')
);

const onResponseTimeDrill = () =>
  cardDialog.value?.open({
    metric: 'slowest_first_responses',
    heading: t('HOME_OVERVIEW.DRILLDOWN.SLOWEST_TITLE'),
    description: t('HOME_OVERVIEW.DRILLDOWN.SLOWEST_DESCRIPTION'),
    count: 0,
  });

const aiShareDetail = computed(() => {
  const { share } = metrics.value.ai_conversations;
  return share === null
    ? ''
    : t('HOME_OVERVIEW.METRICS.AI_CONVERSATIONS_SHARE', {
        share: Math.round(share),
      });
});

const handoff = computed(() => metrics.value.handoff);
// The handoff moves in percentage points: 31% → 27% is "▼ 4 p.p.".
const handoffDelta = computed(() => {
  const { rate, previous_rate: previousRate } = handoff.value;
  if (rate === null || previousRate === null) return null;
  return Math.round(rate - previousRate);
});

const formatRate = rate => (rate === null ? '—' : `${Math.round(rate)}%`);

// Same chart as Funil → Conversão. Its drill-down reads the reports API,
// which only administrators and managers can open.
const canDrill = computed(() =>
  ['administrator', 'manager'].includes(currentRole.value)
);

const funnelStages = computed(() =>
  camelcaseKeys(metrics.value.funnel, { deep: true }).map(stage =>
    canDrill.value ? stage : { ...stage, drillable: false }
  )
);

// "Agendamentos após follow-up" has its own dialog, with the rows that come
// with the page; every other card lists its conversations on demand.
const onCardDrill = card => {
  if (card.key === 'after_follow_up') {
    followUpDialog.value?.open();
    return;
  }
  cardDialog.value?.open({
    metric: card.key,
    title: card.title,
    count: metrics.value[card.key].total,
  });
};

const TODAY_TITLES = {
  new_leads_today: 'HOME_OVERVIEW.TODAY.NEW_LEADS',
  booked_today: 'HOME_OVERVIEW.TODAY.BOOKED',
  tomorrow: 'HOME_OVERVIEW.TODAY.TOMORROW',
};
const TODAY_COUNTS = {
  new_leads_today: () => today.value.new_leads,
  booked_today: () => today.value.booked,
  tomorrow: () => today.value.tomorrow.scheduled,
};

const onTodayDrill = metric =>
  cardDialog.value?.open({
    metric,
    title: t(TODAY_TITLES[metric]),
    count: TODAY_COUNTS[metric](),
  });

// Origem dos leads lists the period's leads; Motivos de perda, the lost ones.
const onPieDrill = (metric, titleKey, slices) =>
  cardDialog.value?.open({
    metric,
    title: t(titleKey),
    count: slices.reduce((sum, slice) => sum + slice.count, 0),
  });

const drillFilters = computed(() => ({
  ...loadedRange.value,
  // None picked reads every caixa in view, like the cards.
  inboxIds: inboxIds.value,
  origem: origem.value || undefined,
}));

const onStageDrill = stage =>
  drilldownDialog.value?.open({
    stageKey: stage.key,
    name: stage.name,
    count: stage.count,
  });

const originSlices = computed(() =>
  metrics.value.origins.map(row => ({
    label:
      row.origem === ORIGEM_NONE_TOKEN
        ? t('HOME_OVERVIEW.FILTERS.ORIGEM_NONE')
        : row.origem,
    count: row.count,
  }))
);

const lossSlices = computed(() =>
  metrics.value.loss_reasons.map(row => ({ label: row.name, count: row.count }))
);
</script>

<template>
  <div class="flex flex-col flex-1 gap-5 px-6 py-5 overflow-auto">
    <p v-if="loadError && !summary" class="text-sm text-n-ruby-11">
      {{ t('HOME_OVERVIEW.LOAD_ERROR') }}
    </p>
    <template v-if="today">
      <section class="flex flex-col gap-1">
        <h1 class="mb-0 text-2xl font-semibold leading-snug text-n-slate-12">
          {{ greeting }}
          <I18nT keypath="HOME_OVERVIEW.GREETING.TODAY" tag="span">
            <template #verb>
              {{ t('HOME_OVERVIEW.GREETING.LEADS_VERB', today.new_leads) }}
            </template>
            <template #leads>
              <span class="text-n-brand">
                {{ t('HOME_OVERVIEW.GREETING.LEADS', today.new_leads) }}
              </span>
            </template>
            <template #booked>
              <span class="text-n-brand">
                {{ t('HOME_OVERVIEW.GREETING.BOOKED', today.booked) }}
              </span>
            </template>
          </I18nT>
        </h1>
        <p
          class="mb-0 text-2xl font-semibold leading-snug"
          :class="
            today.waiting.count
              ? 'text-[#d97706] dark:text-n-amber-11'
              : 'text-n-slate-11'
          "
        >
          {{ t('HOME_OVERVIEW.GREETING.WAITING', today.waiting.count) }}
        </p>
        <p class="mb-0 text-sm text-n-slate-11">
          {{ t('HOME_OVERVIEW.GREETING.DATA_FROM', { inboxes: dataFrom }) }}
        </p>
      </section>

      <HomeTodayCards
        :today="today"
        @open-waiting="waitingDialog?.open()"
        @drill="onTodayDrill"
      />
      <HomeWaitingDialog ref="waitingDialog" :waiting="today.waiting" />
      <FunnelDrilldownDialog ref="drilldownDialog" :filters="drillFilters" />
      <HomeDrilldownDialog ref="cardDialog" :filters="drillFilters" />
      <HomeFollowUpDialog
        v-if="metrics.after_follow_up"
        ref="followUpDialog"
        :after-follow-up="metrics.after_follow_up"
      />

      <HomeFilters
        v-model:period="period"
        v-model:custom-from="customFrom"
        v-model:custom-to="customTo"
        v-model:origem="origem"
        v-model:inbox-ids="inboxIds"
        :inboxes="summary.available_inboxes"
      />

      <div class="grid grid-cols-1 gap-3 sm:grid-cols-2 xl:grid-cols-4">
        <HomeSection
          v-for="card in counterCards"
          :key="card.key"
          :title="card.title"
          v-bind="sectionStatus(card.section)"
          @retry="retrySection(card.section)"
        >
          <MetricSparkCard
            class="h-full"
            :title="card.title"
            :metric="metrics[card.key]"
            :lower-is-better="card.lowerIsBetter"
            :info="card.info"
            drillable
            :buckets="sections[card.section].data.buckets"
            :granularity="sections[card.section].data.granularity"
            @drill="onCardDrill(card)"
          />
        </HomeSection>
      </div>

      <div class="grid grid-cols-1 gap-3 lg:grid-cols-3">
        <HomeSection
          class="lg:col-span-2 lg:row-span-2"
          :title="t('HOME_OVERVIEW.METRICS.FUNNEL')"
          v-bind="sectionStatus('funnel')"
          @retry="retrySection('funnel')"
        >
          <div
            class="flex flex-col h-full gap-3 px-4 py-3 rounded-xl bg-n-solid-2 outline outline-1 outline-n-container"
          >
            <div class="text-sm font-medium text-n-slate-12">
              {{ t('HOME_OVERVIEW.METRICS.FUNNEL') }}
            </div>
            <p v-if="!funnelStages.length" class="text-sm text-n-slate-10">
              {{ t('HOME_OVERVIEW.METRICS.EMPTY') }}
            </p>
            <FunnelChart v-else :stages="funnelStages" @drill="onStageDrill" />
          </div>
        </HomeSection>
        <HomeSection
          :title="t('HOME_OVERVIEW.METRICS.ORIGINS')"
          v-bind="sectionStatus('leads')"
          @retry="retrySection('leads')"
        >
          <PieCard
            class="h-full"
            :title="t('HOME_OVERVIEW.METRICS.ORIGINS')"
            :slices="originSlices"
            @drill="
              onPieDrill('leads', 'HOME_OVERVIEW.METRICS.ORIGINS', originSlices)
            "
          />
        </HomeSection>
        <HomeSection
          :title="t('HOME_OVERVIEW.METRICS.LOSS_REASONS')"
          v-bind="sectionStatus('funnel')"
          @retry="retrySection('funnel')"
        >
          <PieCard
            class="h-full"
            :title="t('HOME_OVERVIEW.METRICS.LOSS_REASONS')"
            :slices="lossSlices"
            @drill="
              onPieDrill(
                'losses',
                'HOME_OVERVIEW.METRICS.LOSS_REASONS',
                lossSlices
              )
            "
          />
        </HomeSection>
      </div>

      <div class="grid grid-cols-1 gap-3 lg:grid-cols-3">
        <HomeSection
          :title="t('HOME_OVERVIEW.METRICS.RESPONSE_TIME')"
          v-bind="sectionStatus('ai')"
          @retry="retrySection('ai')"
        >
          <StatCard
            class="h-full"
            :title="t('HOME_OVERVIEW.METRICS.RESPONSE_TIME_P90')"
            :value="formatDuration(responseTime.p90)"
            :delta="responseDelta"
            :previous-label="formatDuration(responseTime.previous)"
            lower-is-better
            :detail="responseDetail"
            :drillable="responseTime.answered > 0"
            @drill="onResponseTimeDrill"
          />
        </HomeSection>
        <HomeSection
          :title="t('HOME_OVERVIEW.METRICS.AI_CONVERSATIONS')"
          v-bind="sectionStatus('ai')"
          @retry="retrySection('ai')"
        >
          <MetricSparkCard
            class="h-full"
            :title="t('HOME_OVERVIEW.METRICS.AI_CONVERSATIONS')"
            :metric="metrics.ai_conversations"
            :detail="aiShareDetail"
            :buckets="sections.ai.data.buckets"
            :granularity="sections.ai.data.granularity"
          />
        </HomeSection>
        <HomeSection
          :title="t('HOME_OVERVIEW.METRICS.HANDOFF')"
          v-bind="sectionStatus('ai')"
          @retry="retrySection('ai')"
        >
          <StatCard
            class="h-full"
            :title="t('HOME_OVERVIEW.METRICS.HANDOFF')"
            :value="formatRate(handoff.rate)"
            :delta="handoffDelta"
            :previous-label="formatRate(handoff.previous_rate)"
            :delta-unit="t('HOME_OVERVIEW.METRICS.PERCENTAGE_POINTS')"
            lower-is-better
            :detail="
              t('HOME_OVERVIEW.METRICS.HANDOFF_DETAIL', {
                handed: handoff.handed_off,
                total: handoff.ai_conversations,
              })
            "
          />
        </HomeSection>
      </div>
    </template>
  </div>
</template>
