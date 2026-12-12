<script setup>
import { ref, computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { humanDuration, percentOf } from './helpers';

const props = defineProps({
  distribution: {
    type: Object,
    default: () => ({ rows: [], total: {}, hours: [] }),
  },
  loading: { type: Boolean, default: false },
});

const emit = defineEmits(['selectAgent']);

const { t } = useI18n();

const sortKey = ref('received');
const sortDirection = ref('desc');

const total = computed(() => props.distribution.total || {});
const hours = computed(() => props.distribution.hours || []);

// "Sem agente" stays last so the lines add up to the total line below them.
const sortedRows = computed(() => {
  const rows = props.distribution.rows || [];
  const agents = rows.filter(row => row.agent_id);
  const noAgent = rows.filter(row => !row.agent_id);
  const sign = sortDirection.value === 'asc' ? 1 : -1;
  const sorted = [...agents].sort((a, b) =>
    sortKey.value === 'agent'
      ? sign * (a.agent_name || '').localeCompare(b.agent_name || '')
      : sign * (a.received - b.received)
  );
  return [...sorted, ...noAgent];
});

const maxPerHour = computed(() =>
  Math.max(
    1,
    ...(props.distribution.rows || []).flatMap(row =>
      Object.values(row.hours || {})
    )
  )
);

const toggleSort = key => {
  if (sortKey.value === key) {
    sortDirection.value = sortDirection.value === 'asc' ? 'desc' : 'asc';
  } else {
    sortKey.value = key;
    sortDirection.value = key === 'agent' ? 'asc' : 'desc';
  }
};

const sortIcon = key => {
  if (sortKey.value !== key) return 'i-lucide-arrow-up-down text-n-slate-9';
  return sortDirection.value === 'asc'
    ? 'i-lucide-arrow-up text-n-brand'
    : 'i-lucide-arrow-down text-n-brand';
};

const heatClass = count => {
  if (!count) return 'bg-n-alpha-1 text-n-slate-9';
  const ratio = count / maxPerHour.value;
  if (ratio <= 0.25) return 'bg-n-blue-3 text-n-blue-11';
  if (ratio <= 0.5) return 'bg-n-blue-5 text-n-blue-12';
  if (ratio <= 0.75) return 'bg-n-blue-7 text-n-blue-12';
  return 'bg-n-blue-9 text-white';
};

const avgLabel = seconds =>
  seconds == null
    ? t('IA_HUMAN_DISTRIBUTION_REPORT.DASH')
    : humanDuration(seconds);
</script>

<template>
  <div
    class="bg-n-solid-2 outline outline-1 outline-n-container rounded-xl shadow overflow-x-auto"
  >
    <table class="w-full text-sm">
      <thead class="bg-n-slate-1 text-n-slate-12">
        <tr>
          <th class="text-left px-5 py-3 font-medium whitespace-nowrap">
            <button
              type="button"
              class="inline-flex items-center gap-1"
              @click="toggleSort('agent')"
            >
              {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.AGENT') }}
              <span class="size-3.5" :class="sortIcon('agent')" />
            </button>
          </th>
          <th class="text-left px-5 py-3 font-medium whitespace-nowrap">
            <button
              type="button"
              class="inline-flex items-center gap-1"
              @click="toggleSort('received')"
            >
              {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.RECEIVED') }}
              <span class="size-3.5" :class="sortIcon('received')" />
            </button>
          </th>
          <th class="text-left px-5 py-3 font-medium whitespace-nowrap">
            {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.PERCENT') }}
          </th>
          <th class="text-left px-5 py-3 font-medium whitespace-nowrap">
            {{
              $t(
                'IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.WITHOUT_HUMAN_REPLY'
              )
            }}
          </th>
          <th class="text-left px-5 py-3 font-medium whitespace-nowrap">
            {{
              $t('IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.AVG_FIRST_REPLY')
            }}
          </th>
          <th class="text-left px-5 py-3 font-medium whitespace-nowrap">
            <div>
              {{
                $t('IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.ALONG_THE_DAY')
              }}
            </div>
            <div class="flex gap-1 mt-1">
              <span
                v-for="hour in hours"
                :key="hour"
                class="w-7 text-center text-xs font-normal text-n-slate-11"
              >
                {{
                  $t('IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.HOUR', { hour })
                }}
              </span>
            </div>
          </th>
        </tr>
      </thead>
      <tbody class="divide-y divide-n-slate-2">
        <tr
          v-for="row in sortedRows"
          :key="row.agent_id || 'none'"
          class="text-n-slate-12 hover:bg-n-alpha-1"
        >
          <td class="px-5 py-3 whitespace-nowrap">
            <button
              type="button"
              class="hover:underline text-left"
              :class="row.agent_id ? 'text-n-brand' : 'italic text-n-slate-11'"
              @click="emit('selectAgent', row.agent_id || 'none')"
            >
              {{
                row.agent_name || $t('IA_HUMAN_DISTRIBUTION_REPORT.NO_AGENT')
              }}
            </button>
          </td>
          <td class="px-5 py-3 font-medium">{{ row.received }}</td>
          <td class="px-5 py-3">
            {{ percentOf(row.received, total.received) }}
          </td>
          <td class="px-5 py-3 text-n-ruby-11">
            {{ row.without_human_reply }}
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            {{ avgLabel(row.avg_first_reply_seconds) }}
          </td>
          <td class="px-5 py-3">
            <div class="flex gap-1">
              <span
                v-for="hour in hours"
                :key="hour"
                class="w-7 h-6 rounded flex items-center justify-center text-xs"
                :class="heatClass(row.hours[hour])"
              >
                {{ row.hours[hour] || '·' }}
              </span>
            </div>
          </td>
        </tr>
        <tr v-if="sortedRows.length" class="text-n-slate-12 font-medium">
          <td class="px-5 py-3">
            {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.TOTAL') }}
          </td>
          <td class="px-5 py-3">{{ total.received }}</td>
          <td class="px-5 py-3">
            {{ percentOf(total.received, total.received) }}
          </td>
          <td class="px-5 py-3 text-n-ruby-11">
            {{ total.without_human_reply }}
          </td>
          <td class="px-5 py-3 whitespace-nowrap">
            {{ avgLabel(total.avg_first_reply_seconds) }}
          </td>
          <td class="px-5 py-3 text-xs font-normal text-n-slate-11">
            {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.DISTRIBUTION.HOURS_HINT') }}
          </td>
        </tr>
        <tr v-if="!sortedRows.length && !loading">
          <td colspan="6" class="px-5 py-8 text-center text-n-slate-11">
            {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.EMPTY_STATE') }}
          </td>
        </tr>
        <tr v-if="loading">
          <td colspan="6" class="px-5 py-8 text-center text-n-slate-11">
            {{ $t('IA_HUMAN_DISTRIBUTION_REPORT.LOADING') }}
          </td>
        </tr>
      </tbody>
    </table>
  </div>
</template>
