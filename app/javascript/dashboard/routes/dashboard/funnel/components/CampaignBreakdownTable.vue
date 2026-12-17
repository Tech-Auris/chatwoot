<script setup>
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { formatCents } from 'shared/helpers/currencyHelper';
import RevenueCell from './RevenueCell.vue';

// Table sitting below the funnel chart. Each row is one Meta ad (grouped by
// the Cloud referral's `source_id`, `kind: 'ad'`) or one campaign sent from
// AurisChat (`kind: 'internal_campaign'`) or one trackable WhatsApp link
// (`trackedLink: true`, no spend), with the same funnel buckets the
// KPI strip above uses so a value in the grid always reconciles with the
// aggregate. The bucket "Em qualificação" is the first funnel stage past the
// entry point — the other three follow the KPI columns 1:1.
defineProps({
  rows: {
    type: Array,
    default: () => [],
  },
});

// Emitted with the ad row when its Leads count is clicked.
const emit = defineEmits(['drill']);

const { t } = useI18n();
const route = useRoute();

const isInternalCampaign = row => row.kind === 'internal_campaign';

const campaignReportRoute = row => ({
  name: 'campaigns_whatsapp_report',
  params: { accountId: route.params.accountId, campaignId: row.displayId },
});

// Restrict the ad link to http(s) so a rogue webhook (unlikely, since these
// come from Meta, but this table also renders anything an operator seeded
// through additional_attributes) can't sneak a javascript: URL into href.
const toHttpUrl = url => {
  if (!url) return null;
  try {
    return ['http:', 'https:'].includes(new URL(url).protocol) ? url : null;
  } catch {
    return null;
  }
};

const formatRate = value => {
  if (value === null || value === undefined) return '--';
  return `${Number(value).toFixed(1)}%`;
};

const formatMoney = cents => {
  if (cents === null || cents === undefined) return '--';
  return formatCents(cents);
};

const formatRoas = roas =>
  roas === null || roas === undefined ? '--' : `${Number(roas).toFixed(2)}×`;
</script>

<template>
  <div>
    <div v-if="!rows.length" class="py-10 text-center text-n-slate-11 text-sm">
      {{ t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.EMPTY_STATE') }}
    </div>
    <div v-else class="overflow-x-auto">
      <table class="w-full text-sm text-n-slate-12">
        <thead>
          <tr
            class="text-left text-xs font-medium text-n-slate-11 border-b border-n-weak"
          >
            <th class="py-2 pr-3 whitespace-nowrap">
              {{
                t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.AD_ID')
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap">
              {{
                t(
                  'FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.AD_TITLE'
                )
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.LEADS')
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t(
                  'FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.QUALIFYING'
                )
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t(
                  'FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.SCHEDULING'
                )
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t(
                  'FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.CONFIRMATION'
                )
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t(
                  'FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.ATTENDANCE'
                )
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t(
                  'FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.REVENUE'
                )
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.SPEND')
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.CPL')
              }}
            </th>
            <th class="py-2 pr-3 whitespace-nowrap text-right">
              {{
                t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.CPA')
              }}
            </th>
            <th class="py-2 pr-0 whitespace-nowrap text-right">
              {{
                t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.HEADERS.ROAS')
              }}
            </th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="row in rows"
            :key="`${row.kind}-${row.sourceId}`"
            class="border-b border-n-weak/50 last:border-b-0"
          >
            <td
              class="py-3 pr-3 whitespace-nowrap font-mono text-xs text-n-slate-11"
            >
              {{ isInternalCampaign(row) ? row.displayId : row.sourceId }}
            </td>
            <td class="py-3 pr-3">
              <div
                v-if="isInternalCampaign(row)"
                class="flex flex-wrap items-center gap-2"
              >
                <router-link
                  :to="campaignReportRoute(row)"
                  class="text-n-blue-9 hover:underline"
                >
                  {{ row.title }}
                </router-link>
                <span
                  class="px-1.5 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11 whitespace-nowrap"
                >
                  {{
                    t(
                      'FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.INTERNAL_CAMPAIGN'
                    )
                  }}
                </span>
              </div>
              <a
                v-else-if="toHttpUrl(row.sourceUrl)"
                :href="toHttpUrl(row.sourceUrl)"
                target="_blank"
                rel="noopener noreferrer"
                class="text-n-blue-9 hover:underline"
              >
                {{
                  row.title ||
                  t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.UNTITLED_AD')
                }}
              </a>
              <div
                v-else-if="row.trackedLink"
                class="flex flex-wrap items-center gap-2"
              >
                <span>{{ row.title }}</span>
                <span
                  class="px-1.5 py-0.5 text-xs rounded-md bg-n-alpha-2 text-n-slate-11 whitespace-nowrap"
                >
                  {{
                    t(
                      'FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.TRACKED_LINK'
                    )
                  }}
                </span>
              </div>
              <span v-else>
                {{
                  row.title ||
                  t('FUNNEL_CONVERSION_REPORTS.CAMPAIGN_BREAKDOWN.UNTITLED_AD')
                }}
              </span>
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right font-medium">
              <button
                type="button"
                class="group inline-flex items-center justify-end gap-1 text-n-slate-12 hover:text-n-brand"
                @click="emit('drill', row)"
              >
                {{ row.leads }}
                <Icon
                  icon="i-lucide-external-link"
                  class="size-3 text-n-slate-10 group-hover:text-n-brand"
                />
              </button>
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right">
              <div class="font-medium leading-tight">
                {{ row.qualifying.count }}
              </div>
              <div class="text-xs text-n-slate-11 leading-tight">
                {{ formatRate(row.qualifying.rate) }}
              </div>
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right">
              <div class="font-medium leading-tight">
                {{ row.scheduling.count }}
              </div>
              <div class="text-xs text-n-slate-11 leading-tight">
                {{ formatRate(row.scheduling.rate) }}
              </div>
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right">
              <div class="font-medium leading-tight">
                {{ row.confirmation.count }}
              </div>
              <div class="text-xs text-n-slate-11 leading-tight">
                {{ formatRate(row.confirmation.rate) }}
              </div>
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right">
              <div class="font-medium leading-tight">
                {{ row.attendance.count }}
              </div>
              <div class="text-xs text-n-slate-11 leading-tight">
                {{ formatRate(row.attendance.rate) }}
              </div>
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right">
              <RevenueCell
                v-if="row.revenueSource"
                :cents="row.revenueCents"
                :estimated-count="row.estimatedAttendanceCount"
              />
              <span v-else>--</span>
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right font-medium">
              {{ formatMoney(row.spendCents) }}
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right">
              {{ formatMoney(row.cplCents) }}
            </td>
            <td class="py-3 pr-3 whitespace-nowrap text-right">
              {{ formatMoney(row.cpaCents) }}
            </td>
            <td class="py-3 pr-0 whitespace-nowrap text-right font-medium">
              {{ formatRoas(row.roas) }}
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
