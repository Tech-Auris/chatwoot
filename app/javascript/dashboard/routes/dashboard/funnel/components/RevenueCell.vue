<script setup>
import { useI18n } from 'vue-i18n';
import { formatCents } from 'shared/helpers/currencyHelper';

// Revenue of a campaign row (Marketing › Analytics and the funnel's campaign
// breakdown): the amount, plus "≈ N" when N attendances had no payment and
// were valued at their expected value or the average ticket.
defineProps({
  cents: {
    type: Number,
    default: null,
  },
  estimatedCount: {
    type: Number,
    default: 0,
  },
});

const { t } = useI18n();
</script>

<template>
  <span class="inline-flex items-center justify-end gap-1.5 whitespace-nowrap">
    {{ cents === null || cents === undefined ? '—' : formatCents(cents) }}
    <span
      v-if="estimatedCount > 0"
      v-tooltip.top="
        t('MARKETING_ANALYTICS_REPORT.ESTIMATED_TOOLTIP', {
          count: estimatedCount,
        })
      "
      class="px-1.5 py-0.5 text-xs font-medium rounded-md bg-n-amber-3 text-n-amber-11"
    >
      {{
        t('MARKETING_ANALYTICS_REPORT.ESTIMATED_BADGE', {
          count: estimatedCount,
        })
      }}
    </span>
  </span>
</template>
