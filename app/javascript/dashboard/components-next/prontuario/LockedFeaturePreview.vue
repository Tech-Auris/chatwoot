<script setup>
import { ref, computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import UpgradeInviteDialog from './UpgradeInviteDialog.vue';

// A screen of the Prontuário Auris seen by a Free account: fixed sample data,
// marked "Exemplo" (nothing real), with the upgrade invite on top.
const props = defineProps({
  screen: {
    type: String,
    required: true,
    validator: value =>
      ['medical_record', 'proposals', 'financial'].includes(value),
  },
});

const { t } = useI18n();
const invite = ref(null);

const SAMPLES = {
  medical_record: [
    ['Maria Exemplo', '12/03', 'MEDICAL_RECORD.ROW_1'],
    ['João Exemplo', '10/03', 'MEDICAL_RECORD.ROW_2'],
    ['Ana Exemplo', '07/03', 'MEDICAL_RECORD.ROW_3'],
  ],
  proposals: [
    ['Maria Exemplo', 'R$ 1.200,00', 'PROPOSALS.ROW_1'],
    ['João Exemplo', 'R$ 850,00', 'PROPOSALS.ROW_2'],
    ['Ana Exemplo', 'R$ 2.400,00', 'PROPOSALS.ROW_3'],
  ],
  financial: [
    ['Maria Exemplo', 'R$ 350,00', 'FINANCIAL.ROW_1'],
    ['João Exemplo', 'R$ 280,00', 'FINANCIAL.ROW_2'],
    ['Ana Exemplo', 'R$ 600,00', 'FINANCIAL.ROW_3'],
  ],
};

const key = computed(() => props.screen.toUpperCase());
const rows = computed(() => SAMPLES[props.screen]);
const openInvite = () => invite.value.open(props.screen);

onMounted(openInvite);
</script>

<template>
  <div class="flex flex-col w-full h-full overflow-auto bg-n-solid-1">
    <div
      class="flex flex-wrap items-center justify-between gap-3 px-6 pt-5 pb-4 border-b border-n-weak"
    >
      <div>
        <h1
          class="flex items-center gap-2 m-0 text-2xl font-semibold leading-tight text-n-slate-12"
        >
          {{ t(`PRONTUARIO_UPGRADE.PREVIEW.${key}.TITLE`) }}
          <span
            class="px-2 text-xs font-semibold leading-5 uppercase rounded bg-n-amber-3 text-n-amber-11"
          >
            {{ t('PRONTUARIO_UPGRADE.PREVIEW.SAMPLE') }}
          </span>
        </h1>
        <p class="mt-1 mb-0 text-sm text-n-slate-11">
          {{ t(`PRONTUARIO_UPGRADE.PREVIEW.${key}.SUBTITLE`) }}
        </p>
      </div>
      <Button
        :label="t('PRONTUARIO_UPGRADE.CONTRACT')"
        icon="i-lucide-lock"
        size="sm"
        @click="openInvite"
      />
    </div>
    <ul class="flex flex-col gap-2 p-6 m-0 list-none opacity-70">
      <li
        v-for="[name, value, text] in rows"
        :key="name"
        class="flex items-center justify-between gap-4 p-4 rounded-lg outline outline-1 outline-n-weak"
      >
        <div class="min-w-0">
          <p class="m-0 text-sm font-medium text-n-slate-12">{{ name }}</p>
          <p class="m-0 text-sm text-n-slate-11">
            {{ t(`PRONTUARIO_UPGRADE.PREVIEW.${text}`) }}
          </p>
        </div>
        <span class="text-sm font-medium text-n-slate-12">{{ value }}</span>
      </li>
    </ul>
    <UpgradeInviteDialog ref="invite" />
  </div>
</template>
