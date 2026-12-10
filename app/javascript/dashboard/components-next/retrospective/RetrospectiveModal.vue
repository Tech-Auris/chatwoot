<script setup>
import { ref, computed } from 'vue';
import { useI18n, I18nT } from 'vue-i18n';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { useRetrospective, RETROSPECTIVE_YEAR } from './useRetrospective';
import {
  GLOWS,
  KPI_GLOWS,
  CARD,
  GRAIN,
  FONT_DISPLAY,
  FONT_TEXT,
  FONT_MONO,
  VERB,
  GLASS,
  GLASS_NODE,
  BUTTON_PRIMARY,
  BUTTON_GLASS,
  BUTTON_DARK,
  KICKER,
} from './theme';

// Served from public/, bound at runtime so the Vite build does not try to import it.
const WORDMARK_SRC = '/brand-assets/auris-wordmark-white.png';

const { t, locale } = useI18n();
const { retrospective, close } = useRetrospective();

const current = ref(0);
const slides = computed(() => retrospective.value.slides);
const total = computed(() => slides.value.length);
// Past the last KPI comes the "Happy New Year" slide.
const slide = computed(() => slides.value[current.value]);
const i18nBase = computed(
  () => `RETROSPECTIVE.SLIDES.${slide.value.key.toUpperCase()}`
);

const glowClass = computed(() =>
  slide.value
    ? GLOWS[KPI_GLOWS[current.value % KPI_GLOWS.length]]
    : GLOWS.horizon
);

const localeTag = computed(() => locale.value.replace('_', '-'));
const formatNumber = value =>
  new Intl.NumberFormat(localeTag.value).format(value);
// Dates come as the clinic's local "YYYY-MM-DD…", shown as they are.
const formatDay = (isoDate, options) => {
  const [year, month, day] = isoDate.slice(0, 10).split('-').map(Number);
  return new Intl.DateTimeFormat(localeTag.value, {
    ...options,
    timeZone: 'UTC',
  }).format(new Date(Date.UTC(year, month - 1, day)));
};
const DAY_MONTH = { day: '2-digit', month: '2-digit' };

const UNITS = { hours_saved: 'h', response_time: 's' };
const CHIP_PARAMS = {
  ai_conversations: chip => ({ count: formatNumber(chip.messages) }),
  appointments: chip => {
    const month = formatDay(`${chip.month}-01`, { month: 'long' });
    return {
      month: month.charAt(0).toUpperCase() + month.slice(1),
      count: formatNumber(chip.count),
    };
  },
  after_hours: chip => ({
    time: chip.at.slice(11, 16),
    date: formatDay(chip.at, DAY_MONTH),
  }),
  reengaged: chip => ({ count: formatNumber(chip.sent) }),
  response_time: chip => ({
    date: formatDay(chip.date, DAY_MONTH),
    count: formatNumber(chip.count),
  }),
};

const chipValue = computed(() => {
  const { key, chip } = slide.value;
  if (!chip) return null;
  return t(`${i18nBase.value}.CHIP_VALUE`, CHIP_PARAMS[key](chip));
});

// Only the first KPI slide says which period the numbers cover.
const dataRange = computed(() =>
  t('RETROSPECTIVE.DATA_RANGE', {
    from: formatDay(retrospective.value.from, DAY_MONTH),
    to: formatDay(retrospective.value.to, { ...DAY_MONTH, year: 'numeric' }),
  })
);

const next = () => {
  if (current.value < total.value) current.value += 1;
};
const back = () => {
  if (current.value > 0) current.value -= 1;
};
const replay = () => {
  current.value = 0;
};

useKeyboardEvents({
  Escape: { action: close },
  ArrowLeft: { action: back },
  ArrowRight: { action: next },
});
</script>

<template>
  <Teleport to="body">
    <div
      class="fixed inset-0 z-[100] flex items-center justify-center bg-black/70 backdrop-blur-sm"
    >
      <div :class="CARD">
        <div :class="glowClass" />
        <div :class="GRAIN" />

        <div class="relative flex gap-1">
          <span
            v-for="index in total + 1"
            :key="index"
            class="h-[3px] flex-1 rounded-full"
            :class="index - 1 <= current ? 'bg-white' : 'bg-white/25'"
          />
        </div>

        <header class="relative mt-5 flex items-center justify-between">
          <img :src="WORDMARK_SRC" alt="Auris" class="h-10 w-auto" />
          <div class="flex items-center gap-4 text-white">
            <span v-if="slide" class="text-sm text-white/70" :class="FONT_MONO">
              {{ t('RETROSPECTIVE.COUNTER', { current: current + 1, total }) }}
            </span>
            <button
              class="flex"
              :aria-label="t('RETROSPECTIVE.CLOSE')"
              @click="close"
            >
              <span class="i-lucide-x size-6" />
            </button>
          </div>
        </header>

        <template v-if="slide">
          <main class="relative mt-12 flex flex-1 flex-col">
            <p :class="KICKER">
              {{ t(`${i18nBase}.KICKER`, { year: RETROSPECTIVE_YEAR }) }}
            </p>
            <p
              class="mt-4 text-7xl font-black leading-none tracking-tight text-white"
              :class="FONT_DISPLAY"
            >
              {{ formatNumber(slide.value) }}
              <span v-if="UNITS[slide.key]" class="-ml-1 text-5xl">
                {{ UNITS[slide.key] }}
              </span>
            </p>
            <I18nT
              :keypath="`${i18nBase}.TEXT`"
              tag="p"
              class="mt-6 text-3xl font-bold leading-tight tracking-tight text-white"
              :class="FONT_DISPLAY"
            >
              <template #verb>
                <em :class="VERB">{{ t(`${i18nBase}.VERB`) }}</em>
              </template>
              <template #clinic>{{ retrospective.account_name }}</template>
            </I18nT>
            <p
              v-if="slide.days"
              class="mt-5 text-base font-light text-[rgba(224,234,250,.74)]"
              :class="FONT_TEXT"
            >
              {{ t(`${i18nBase}.SUPPORT`, { days: formatNumber(slide.days) }) }}
            </p>
            <div v-if="chipValue" class="mt-8" :class="GLASS">
              <span :class="GLASS_NODE" />
              <div>
                <p
                  class="text-[11px] uppercase tracking-[0.14em] text-[rgba(220,230,245,.62)]"
                  :class="FONT_MONO"
                >
                  {{ t(`${i18nBase}.CHIP_LABEL`) }}
                </p>
                <p class="text-lg font-bold text-white" :class="FONT_DISPLAY">
                  {{ chipValue }}
                </p>
              </div>
            </div>
          </main>

          <footer class="relative flex items-center justify-between gap-3">
            <button
              v-if="current > 0"
              class="flex items-center gap-2"
              :class="BUTTON_GLASS"
              @click="back"
            >
              <span class="i-lucide-arrow-left size-4" />
              {{ t('RETROSPECTIVE.BACK') }}
            </button>
            <span v-else />
            <button
              class="flex items-center gap-2"
              :class="BUTTON_PRIMARY"
              @click="next"
            >
              {{ t('RETROSPECTIVE.NEXT') }}
              <span class="i-lucide-arrow-right size-4" />
            </button>
          </footer>
          <p
            v-if="current === 0"
            class="relative mt-4 text-center text-[11px] text-white/60"
            :class="FONT_MONO"
          >
            {{ dataRange }}
          </p>
        </template>

        <template v-else>
          <main class="relative mt-16 flex flex-1 flex-col text-center">
            <p
              class="text-6xl font-black leading-none tracking-tight text-white"
              :class="FONT_DISPLAY"
            >
              {{ t('RETROSPECTIVE.FINAL.TITLE') }}
            </p>
            <I18nT
              keypath="RETROSPECTIVE.FINAL.SUBTITLE"
              tag="p"
              class="mt-6 text-2xl font-bold leading-tight text-white"
              :class="FONT_DISPLAY"
            >
              <template #year>
                <em :class="VERB">{{ RETROSPECTIVE_YEAR + 1 }}</em>
              </template>
            </I18nT>
            <p
              class="mt-5 text-base font-light text-[rgba(224,234,250,.74)]"
              :class="FONT_TEXT"
            >
              {{ t('RETROSPECTIVE.FINAL.THANKS') }}
            </p>
          </main>
          <footer class="relative flex items-center justify-between gap-3">
            <button :class="BUTTON_DARK" @click="replay">
              {{ t('RETROSPECTIVE.FINAL.REPLAY') }}
            </button>
            <button :class="BUTTON_DARK" @click="close">
              {{ t('RETROSPECTIVE.FINAL.CLOSE') }}
            </button>
          </footer>
        </template>
      </div>
    </div>
  </Teleport>
</template>
