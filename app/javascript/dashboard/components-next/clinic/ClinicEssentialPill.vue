<script setup>
import { computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { useClinicReadiness } from 'dashboard/composables/useClinicReadiness';

// "Cadastro essencial X de 4 · Continuar": on top of every screen while the manager's essentials
// are missing (administrators and managers of migrated accounts). It opens the clinic overview on
// the next missing item (`?abrirBloco=<item>`), which opens the guided setup on its block.
const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const accountId = useMapGetter('getCurrentAccountId');
const { readiness, isAvailable, load } = useClinicReadiness();

const CLINIC_ROUTES = ['clinic_settings_index', 'clinic_overview_index'];

const progress = computed(() => readiness.value?.essential_progress);
const nextEssential = computed(() =>
  readiness.value?.essentials.find(
    item => item.key !== 'identity' && !item.done
  )
);
const isVisible = computed(
  () => isAvailable.value && progress.value && nextEssential.value
);

const refresh = () => load().catch(() => {});

watch([accountId, isAvailable], refresh, { immediate: true });
// The clinic's data changes in its settings: read the readiness again on the way out.
watch(
  () => route.name,
  (_name, previous) => {
    if (CLINIC_ROUTES.includes(previous)) refresh();
  }
);

const goToOverview = () =>
  router.push({
    name: 'clinic_overview_index',
    params: { accountId: accountId.value },
    query: { abrirBloco: nextEssential.value.item },
  });
</script>

<template>
  <div v-if="isVisible" class="flex justify-end px-4 py-1.5 bg-n-background">
    <button
      v-tooltip.bottom="
        t('CLINIC_OVERVIEW.PILL.NEXT_STEP', {
          step: t(
            `CLINIC_OVERVIEW.ESSENTIALS.${nextEssential.key.toUpperCase()}`
          ).toLowerCase(),
        })
      "
      type="button"
      class="flex items-center gap-2 py-1 pl-3 pr-1.5 text-sm font-semibold text-white rounded-full bg-n-brand hover:brightness-110"
      @click="goToOverview"
    >
      <span class="i-lucide-rocket size-4" />
      <span class="hidden md:inline">{{
        t('CLINIC_OVERVIEW.PILL.LABEL')
      }}</span>
      <span class="px-2 py-0.5 text-xs rounded-full bg-white/20 tabular-nums">
        {{
          t('CLINIC_OVERVIEW.PILL.COUNT', {
            done: progress.done,
            total: progress.total,
          })
        }}
      </span>
      <span class="hidden pr-1.5 sm:inline">
        {{ t('CLINIC_OVERVIEW.PILL.CONTINUE') }}
      </span>
    </button>
  </div>
</template>
