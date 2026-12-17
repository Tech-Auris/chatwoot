<script setup>
import { computed, onBeforeUnmount, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { useGuidedSetup } from './useGuidedSetup';
import { categoryCount } from './catalog';

// The final screen after "Concluir" (the Dashboard's TelaFinal): four steps light up one by one
// (STEP_MS, only reading rhythm) while the completion is stamped (`ready`); then "Sua clínica está
// com pré-cadastro completo" and "Abrir o painel".
const STEP_MS = 650;

const props = defineProps({
  ready: { type: Boolean, default: false },
});
const emit = defineEmits(['openPanel']);
const { t } = useI18n();
const { state, unitOptions } = useGuidedSetup();
const globalConfig = useMapGetter('globalConfig/get');
const lit = ref(0);
let timer;

const steps = computed(() => {
  const { catalog } = state;
  const insurers = t(
    'GUIDED_SETUP.FINAL.INSURERS_COUNT',
    catalog.insurers.length
  );
  return [
    {
      phrase: t('GUIDED_SETUP.FINAL.UNITS'),
      result: t('GUIDED_SETUP.FINAL.UNITS_DONE', unitOptions.value.length),
    },
    {
      phrase: t('GUIDED_SETUP.FINAL.PROCEDURES'),
      result: t('GUIDED_SETUP.FINAL.PROCEDURES_DONE', {
        procedures: t(
          'GUIDED_SETUP.FINAL.PROCEDURES_COUNT',
          catalog.procedures.length
        ),
        categories: t(
          'GUIDED_SETUP.FINAL.CATEGORIES_COUNT',
          categoryCount(catalog.procedures)
        ),
      }),
    },
    {
      phrase: t('GUIDED_SETUP.FINAL.INSURERS'),
      result: catalog.tables.length
        ? t('GUIDED_SETUP.FINAL.INSURERS_DONE_TABLES', {
            insurers,
            tables: t('GUIDED_SETUP.FINAL.TABLES_COUNT', catalog.tables.length),
          })
        : t('GUIDED_SETUP.FINAL.INSURERS_DONE', { insurers }),
    },
    {
      phrase: t('GUIDED_SETUP.FINAL.PROFESSIONALS'),
      result: t(
        'GUIDED_SETUP.FINAL.PROFESSIONALS_DONE',
        catalog.professionals.length
      ),
    },
  ];
});
const isDone = computed(
  () => props.ready && lit.value >= steps.value.length
);

onMounted(() => {
  timer = setInterval(() => {
    lit.value += 1;
    if (lit.value >= steps.value.length) clearInterval(timer);
  }, STEP_MS);
});
onBeforeUnmount(() => clearInterval(timer));
</script>

<template>
  <div
    class="fixed inset-0 z-50 flex items-center justify-center px-6 overflow-hidden isolate bg-glow-black text-glow-core"
    role="status"
    aria-live="polite"
  >
    <div
      aria-hidden="true"
      class="absolute -z-10 -right-1/4 -top-1/3 -bottom-1/3 w-3/5 opacity-70 blur-3xl bg-glow-stage"
    />
    <div class="w-full max-w-md">
      <img :src="globalConfig.logoDark" alt="" class="w-auto h-10 mb-8" />
      <p class="font-mono uppercase text-2xs tracking-widest opacity-70">
        {{ state.clinic.name }}
      </p>
      <h2
        class="mt-2 text-2xl font-semibold leading-snug font-display text-balance"
      >
        {{
          isDone
            ? t('GUIDED_SETUP.FINAL.DONE_TITLE')
            : t('GUIDED_SETUP.FINAL.ORGANIZING')
        }}
      </h2>
      <ul class="m-0 p-0 list-none flex flex-col gap-3 mt-6">
        <li
          v-for="(step, index) in steps"
          :key="step.phrase"
          class="flex items-center gap-3 text-sm transition-opacity"
          :class="{ 'opacity-40': index > lit }"
        >
          <span
            class="flex items-center justify-center border rounded-full size-6 shrink-0"
            :class="
              index < lit
                ? 'border-transparent bg-glow-fill'
                : 'border-white/40'
            "
          >
            <span v-if="index < lit" class="i-lucide-check size-3.5" />
            <span
              v-else-if="index === lit && !isDone"
              class="i-lucide-loader-circle size-3.5 animate-spin motion-reduce:animate-none"
            />
          </span>
          <span class="flex-1">
            {{ index < lit ? step.result : `${step.phrase}…` }}
          </span>
        </li>
      </ul>
      <div v-if="isDone" class="mt-8">
        <p class="mb-0 text-sm opacity-80">
          {{ t('GUIDED_SETUP.FINAL.DONE_TEXT') }}
        </p>
        <button
          type="button"
          class="inline-flex items-center gap-2 px-5 py-2.5 mt-5 text-sm font-medium bg-white rounded-lg text-glow-black hover:bg-white/90"
          @click="emit('openPanel')"
        >
          {{ t('GUIDED_SETUP.FINAL.OPEN_PANEL') }}
          <span class="i-lucide-arrow-right size-4" />
        </button>
      </div>
    </div>
  </div>
</template>
