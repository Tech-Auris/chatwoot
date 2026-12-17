<script setup>
import { ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import PriceTablesStep from './PriceTablesStep.vue';
import InsurersStep from './InsurersStep.vue';
import { useGuidedSetup } from '../useGuidedSetup';

// Block 3, in two sub-screens (the Dashboard's order): "Particular" (the extra price tables), then
// "Convênios" (the insurers). "Avançar" on the first only moves to the second; on the second it
// saves the block in the background. "Voltar" on the second goes back to the first.
const { t } = useI18n();
const { setBlockHooks, setHeader, saveInsurers } = useGuidedSetup();
const phase = ref('particular');

watch(
  phase,
  value =>
    setHeader(
      value === 'particular'
        ? {
            title: t('GUIDED_SETUP.PARTICULAR.TITLE'),
            description: t('GUIDED_SETUP.PARTICULAR.DESCRIPTION'),
          }
        : null
    ),
  { immediate: true }
);

setBlockHooks('insurers', {
  beforeAdvance: () => {
    if (phase.value === 'particular') {
      phase.value = 'insurers';
      return false;
    }
    saveInsurers();
    return true;
  },
  beforeBack: () => {
    if (phase.value !== 'insurers') return false;
    phase.value = 'particular';
    return true;
  },
});
</script>

<template>
  <PriceTablesStep v-if="phase === 'particular'" />
  <InsurersStep v-else />
</template>
