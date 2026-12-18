<script setup>
import { useI18n } from 'vue-i18n';
import OverviewCard from './OverviewCard.vue';
import { timeAgo } from '../../readiness';

// "O que mudou por aqui": the last changes to the clinic's data (activity log, 30 days).
defineProps({
  changes: { type: Array, required: true },
});

const { t, te } = useI18n();

const ACTIONS = { create: 'CREATE', update: 'UPDATE', destroy: 'DESTROY' };

const recordName = type => {
  const key = `CLINIC_OVERVIEW.CHANGES.RECORDS.${type.replace('::', '_').toUpperCase()}`;
  return te(key) ? t(key) : type;
};
</script>

<template>
  <OverviewCard
    icon="i-lucide-history"
    :title="t('CLINIC_OVERVIEW.CHANGES.TITLE')"
    :description="t('CLINIC_OVERVIEW.CHANGES.PERIOD')"
    :help="t('CLINIC_OVERVIEW.CHANGES.HELP')"
  >
    <ul class="flex flex-col m-0 p-0 list-none">
      <li
        v-for="change in changes"
        :key="change.id"
        class="flex items-baseline justify-between gap-3 py-1.5 text-sm"
      >
        <span class="min-w-0 truncate text-n-slate-11">
          <span class="font-medium text-n-slate-12">
            {{ change.actor_name || t('CLINIC_OVERVIEW.CHANGES.AURIS_TEAM') }}
          </span>
          {{
            t(
              `CLINIC_OVERVIEW.CHANGES.ACTIONS.${ACTIONS[change.action] || 'OTHER'}`
            )
          }}
          {{ recordName(change.auditable_type) }}
          <span v-if="change.auditable_label" class="text-n-slate-10">
            · {{ change.auditable_label }}
          </span>
        </span>
        <span class="text-xs shrink-0 text-n-slate-10">
          {{ timeAgo(change.created_at, t) }}
        </span>
      </li>
    </ul>
  </OverviewCard>
</template>
