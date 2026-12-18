<script setup>
import { computed, nextTick, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { useClinicReadiness } from 'dashboard/composables/useClinicReadiness';
import { useScreenTour } from 'dashboard/composables/useScreenTour';
import Button from 'dashboard/components-next/button/Button.vue';
import BaseSettingsHeader from '../../components/BaseSettingsHeader.vue';
import SettingsLayout from '../../SettingsLayout.vue';
import EssentialSetupCard from './components/EssentialSetupCard.vue';
import OverviewTiles from './components/OverviewTiles.vue';
import ReadinessCard from './components/ReadinessCard.vue';
import AssistantToolsCard from './components/AssistantToolsCard.vue';
import ReadinessChecklist from './components/ReadinessChecklist.vue';
import RecentChangesCard from './components/RecentChangesCard.vue';
import { settingsRouteFor } from '../readiness';

// Configurações › Visão geral da clínica: how ready the clinic is for the AI and what is missing.
const { t } = useI18n();
const route = useRoute();
const router = useRouter();
const accountId = useMapGetter('getCurrentAccountId');
const accountGetter = useMapGetter('accounts/getAccount');
const { readiness, load } = useClinicReadiness();
const { open: openTour } = useScreenTour();

const isLoading = ref(true);
const checklist = ref(null);
const checklistSection = ref(null);

const clinicName = computed(() => accountGetter.value(accountId.value)?.name);
const essentialsPending = computed(
  () =>
    readiness.value.essential_progress.done <
    readiness.value.essential_progress.total
);
// The checklist item asked for by the "Cadastro essencial" pill (`?abrirBloco=contact`). The
// guided setup (next story) opens on its block (`item.block`); for now the item is highlighted.
const requestedItem = computed(() => route.query.abrirBloco || '');

const open = ({ item, unitId }) =>
  router.push(settingsRouteFor(accountId.value, item, unitId));

const showChecklist = async () => {
  checklist.value?.expand();
  await nextTick();
  checklistSection.value?.scrollIntoView({
    behavior: 'smooth',
    block: 'start',
  });
};

onMounted(async () => {
  await load();
  isLoading.value = false;
  if (requestedItem.value) showChecklist();
});
</script>

<template>
  <SettingsLayout
    :is-loading="isLoading"
    :loading-message="t('CLINIC_OVERVIEW.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="clinicName || t('CLINIC_OVERVIEW.TITLE')"
        :description="t('CLINIC_OVERVIEW.DESCRIPTION')"
      >
        <template #actions>
          <Button
            v-tooltip.bottom="t('CLINIC_TOUR.HELP_BUTTON')"
            icon="i-lucide-circle-help"
            variant="ghost"
            color="slate"
            size="sm"
            data-tour="botao-ajuda"
            :aria-label="t('CLINIC_TOUR.HELP_BUTTON')"
            @click="openTour(route.name)"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <div v-if="readiness" class="flex flex-col gap-4 pb-8">
        <EssentialSetupCard
          v-if="essentialsPending"
          :essentials="readiness.essentials"
          @open="open"
        />
        <OverviewTiles
          :plan-usage="readiness.plan_usage"
          :pending-count="readiness.pending_count"
          @open="open"
          @show-pending="showChecklist"
        />
        <ReadinessCard :readiness="readiness" @open="open" />
        <AssistantToolsCard
          :tools="readiness.tools"
          :languages="readiness.languages"
        />
        <div ref="checklistSection">
          <ReadinessChecklist
            ref="checklist"
            :items="readiness.items"
            :highlight="requestedItem"
            @open="open"
          />
        </div>
        <RecentChangesCard
          v-if="readiness.recent_changes.length"
          :changes="readiness.recent_changes"
          data-tour="ultimas-alteracoes"
        />
      </div>
    </template>
  </SettingsLayout>
</template>
