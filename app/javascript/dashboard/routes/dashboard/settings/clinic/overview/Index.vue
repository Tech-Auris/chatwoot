<script setup>
import { computed, nextTick, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute, useRouter } from 'vue-router';
import { useMapGetter } from 'dashboard/composables/store';
import { useClinicReadiness } from 'dashboard/composables/useClinicReadiness';
import { useScreenTour } from 'dashboard/composables/useScreenTour';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import GuidedSetup from 'dashboard/components-next/guidedSetup/GuidedSetup.vue';
import BaseSettingsHeader from '../../components/BaseSettingsHeader.vue';
import SettingsLayout from '../../SettingsLayout.vue';
import EssentialSetupCard from './components/EssentialSetupCard.vue';
import OverviewTiles from './components/OverviewTiles.vue';
import ReadinessCard from './components/ReadinessCard.vue';
import AssistantToolsCard from './components/AssistantToolsCard.vue';
import ReadinessChecklist from './components/ReadinessChecklist.vue';
import RecentChangesCard from './components/RecentChangesCard.vue';
import {
  blockFor,
  settingsRouteFor,
  showGuidedSetupButton,
} from '../readiness';

// Configurações › Visão geral da clínica: how ready the clinic is for the AI and what is missing.
// The guided setup ("Cadastro guiado") opens over it: from the header button (after the intro
// dialog), from a checklist item on the item's block, from `?abrirBloco=<item>` (the "Cadastro
// essencial" pill) and from `?guided=1` (the welcome tour's last slide).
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
const introDialog = ref(null);
// null = closed; '' = opens on Clínica; else the block id.
const setupBlock = ref(null);

const clinicName = computed(() => accountGetter.value(accountId.value)?.name);
const essentialsPending = computed(
  () =>
    readiness.value.essential_progress.done <
    readiness.value.essential_progress.total
);
const canShowSetupButton = computed(() =>
  showGuidedSetupButton(readiness.value)
);

const openSetup = (block = '') => {
  setupBlock.value = block;
};
const closeSetup = () => {
  setupBlock.value = null;
  load().catch(() => {});
};
const startFromIntro = () => {
  introDialog.value?.close();
  openSetup();
};

// A checklist item opens its block of the guided setup; the ones without a block (and the
// per-unit rows) open the Configurações › Clínica tab.
const open = ({ item, unitId }) => {
  const block = item && blockFor(readiness.value.items, item);
  if (block && !unitId) openSetup(block);
  else router.push(settingsRouteFor(accountId.value, item, unitId));
};

const showChecklist = async () => {
  checklist.value?.expand();
  await nextTick();
  checklistSection.value?.scrollIntoView({
    behavior: 'smooth',
    block: 'start',
  });
};

const handleQuery = () => {
  const { abrirBloco, guided, ...rest } = route.query;
  if (!abrirBloco && !guided) return;
  router.replace({ query: rest });
  if (guided) openSetup();
  else open({ item: abrirBloco });
};

watch(
  () => route.query,
  () => {
    if (!isLoading.value && readiness.value) handleQuery();
  }
);

onMounted(async () => {
  await load();
  isLoading.value = false;
  if (readiness.value) handleQuery();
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
            v-if="canShowSetupButton"
            data-tour="validar-tudo"
            icon="i-lucide-rocket"
            :label="t('GUIDED_SETUP.OPEN_BUTTON')"
            @click="introDialog.open()"
          />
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
            @open="open"
          />
        </div>
        <RecentChangesCard
          v-if="readiness.recent_changes.length"
          :changes="readiness.recent_changes"
          data-tour="ultimas-alteracoes"
        />
      </div>
      <Dialog
        ref="introDialog"
        :title="t('GUIDED_SETUP.INTRO.TITLE')"
        :cancel-button-label="t('GUIDED_SETUP.INTRO.LATER')"
        :confirm-button-label="t('GUIDED_SETUP.INTRO.START')"
        @confirm="startFromIntro"
      >
        <div class="flex gap-4">
          <span
            class="flex items-center justify-center size-10 shrink-0 rounded-control bg-glow-brand text-glow-core"
          >
            <span class="i-lucide-rocket size-5" />
          </span>
          <div class="flex flex-col gap-2 text-sm text-n-slate-11">
            <p class="mb-0">{{ t('GUIDED_SETUP.INTRO.BODY_1') }}</p>
            <p class="mb-0">{{ t('GUIDED_SETUP.INTRO.BODY_2') }}</p>
          </div>
        </div>
      </Dialog>
      <GuidedSetup
        v-if="setupBlock !== null"
        :initial-block="setupBlock"
        @close="closeSetup"
      />
    </template>
  </SettingsLayout>
</template>
