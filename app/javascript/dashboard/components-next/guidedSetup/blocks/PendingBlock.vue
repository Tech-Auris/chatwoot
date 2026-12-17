<script setup>
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import Button from 'dashboard/components-next/button/Button.vue';
import { useMapGetter } from 'dashboard/composables/store';
import GuidedSetupCard from '../GuidedSetupCard.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import { blockSummary } from '../helpers';

// Placeholder for blocks 3–5 (Convênios, Procedimentos, Profissionais) until their screens land:
// what is registered today and a shortcut to the Configurações › Clínica tab. "Avançar" works.
const emit = defineEmits(['exit']);
const { t } = useI18n();
const router = useRouter();
const accountId = useMapGetter('getCurrentAccountId');
const { state } = useGuidedSetup();

const TABS = {
  insurers: 'INSURANCE',
  procedures: 'PROCEDURES',
  professionals: 'PROFESSIONALS',
};

const openSettings = () => {
  emit('exit');
  router.push({
    name: 'clinic_settings_index',
    params: { accountId: accountId.value },
    query: { tab: TABS[state.current] },
  });
};
</script>

<template>
  <GuidedSetupCard>
    <p class="mb-0 text-sm font-semibold text-n-slate-12">
      {{ blockSummary(state.current, state, t) }}
    </p>
    <p class="mb-0 text-sm text-n-slate-11">
      {{ t('GUIDED_SETUP.PENDING_BLOCK.TEXT') }}
    </p>
    <div>
      <Button
        variant="outline"
        color="slate"
        size="sm"
        icon="i-lucide-external-link"
        :label="t('GUIDED_SETUP.PENDING_BLOCK.OPEN_SETTINGS')"
        @click="openSettings"
      />
    </div>
  </GuidedSetupCard>
</template>
