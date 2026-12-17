<script setup>
import { nextTick, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import { LocalStorage } from 'shared/helpers/localStorage';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { setColorTheme } from 'dashboard/helper/themeHelper';
import GuidedSetupBlockList from './GuidedSetupBlockList.vue';

// The guided setup's shell (the Dashboard's CadastroInicialLayout): on the left (lg+) the glow
// hero "Vamos preparar a sua Auris" with the overall progress, the block list and "Continuar
// depois"; on the right the block header, the scrolling content with the "Role para ver mais"
// hint and the footer (slot). Below lg the left column becomes a top bar with the progress.
const props = defineProps({
  clinicName: { type: String, default: '' },
  blocks: { type: Array, required: true },
  currentId: { type: String, default: '' },
  progress: { type: Number, default: 0 },
  icon: { type: String, required: true },
  eyebrow: { type: String, default: '' },
  title: { type: String, required: true },
  description: { type: String, default: '' },
  // Changes when the screen changes: scrolls the content back to the top.
  scrollKey: { type: String, default: '' },
});

const emit = defineEmits(['select', 'exit']);
const { t } = useI18n();
const globalConfig = useMapGetter('globalConfig/get');

const body = ref(null);
const hasMore = ref(false);
const isDark = ref(document.body.classList.contains('dark'));

const measure = () => {
  const el = body.value;
  if (el) hasMore.value = el.scrollHeight - el.scrollTop - el.clientHeight > 24;
};
const scrollMore = () =>
  body.value?.scrollBy({
    top: Math.round(body.value.clientHeight * 0.75),
    behavior: 'smooth',
  });

let observer;
onMounted(() => {
  observer = new ResizeObserver(measure);
  observer.observe(body.value);
  if (body.value.firstElementChild)
    observer.observe(body.value.firstElementChild);
  measure();
});
onBeforeUnmount(() => observer?.disconnect());
watch(
  () => props.scrollKey,
  async () => {
    if (body.value) body.value.scrollTop = 0;
    await nextTick();
    measure();
  }
);

const toggleTheme = () => {
  isDark.value = !isDark.value;
  LocalStorage.set(
    LOCAL_STORAGE_KEYS.COLOR_SCHEME,
    isDark.value ? 'dark' : 'light'
  );
  setColorTheme(window.matchMedia('(prefers-color-scheme: dark)').matches);
};
</script>

<template>
  <div class="flex h-full overflow-hidden bg-n-c2">
    <aside
      class="relative flex-col hidden px-5 py-6 overflow-hidden w-80 shrink-0 lg:flex compacta:w-72 compacta:py-4"
    >
      <div
        class="relative p-5 mb-6 overflow-hidden isolate rounded-card bg-glow-black text-glow-core compacta:mb-3 compacta:p-4"
      >
        <div
          aria-hidden="true"
          class="absolute -z-10 -right-1/4 -top-1/3 -bottom-1/3 w-3/5 opacity-70 blur-2xl bg-glow-stage"
        />
        <img :src="globalConfig.logoDark" alt="" class="w-auto h-8" />
        <p
          class="mt-5 font-mono uppercase text-2xs tracking-widest opacity-70 compacta:mt-3"
        >
          {{ t('GUIDED_SETUP.HERO.EYEBROW') }}
        </p>
        <p class="mt-1.5 text-xl font-semibold leading-snug font-display">
          {{ t('GUIDED_SETUP.HERO.TITLE') }}
        </p>
        <p class="mt-0.5 text-sm opacity-80 truncate">{{ clinicName }}</p>
        <div class="mt-5 compacta:mt-3">
          <div class="flex items-baseline justify-between">
            <span class="text-xs opacity-80">
              {{ t('GUIDED_SETUP.HERO.PROGRESS') }}
            </span>
            <span class="text-lg font-semibold tabular-nums">
              {{ progress }}%
            </span>
          </div>
          <div
            role="progressbar"
            :aria-valuenow="progress"
            aria-valuemin="0"
            aria-valuemax="100"
            :aria-label="t('GUIDED_SETUP.HERO.PROGRESS_LABEL')"
            class="relative h-2 mt-3 rounded-full bg-white/10"
          >
            <!-- The width is the only dynamic value: an inline style, as in BillingMeter.vue -->
            <div
              class="relative h-full rounded-full transition-all duration-700 bg-glow-fill"
              :style="{ width: `${progress}%` }"
            >
              <span
                v-if="progress > 0"
                class="absolute rounded-full -right-1.5 -top-0.5 size-3 bg-white shadow-glow"
              />
            </div>
          </div>
        </div>
      </div>

      <GuidedSetupBlockList
        :blocks="blocks"
        :current-id="currentId"
        @select="emit('select', $event)"
      />

      <button
        type="button"
        class="relative flex items-center gap-2 px-2 mt-5 text-xs transition-colors text-n-slate-11 hover:text-n-slate-12"
        @click="emit('exit')"
      >
        <span class="i-lucide-log-out size-3.5" />
        {{ t('GUIDED_SETUP.CONTINUE_LATER') }}
      </button>
    </aside>

    <div
      class="relative flex flex-col flex-1 min-w-0 overflow-hidden bg-n-c3 lg:my-3 lg:mr-3 lg:rounded-card"
    >
      <div aria-hidden="true" class="h-1 shrink-0 bg-glow-brand" />
      <button
        type="button"
        class="absolute z-10 items-center justify-center hidden rounded-control size-9 right-3 top-4 lg:flex text-n-slate-11 hover:bg-n-alpha-2"
        :aria-label="
          isDark ? t('GUIDED_SETUP.THEME.LIGHT') : t('GUIDED_SETUP.THEME.DARK')
        "
        @click="toggleTheme"
      >
        <span
          class="size-5"
          :class="isDark ? 'i-lucide-sun' : 'i-lucide-moon'"
        />
      </button>

      <div class="px-4 py-3 border-b shrink-0 border-n-weak lg:hidden">
        <div class="flex items-center justify-between gap-2">
          <button
            type="button"
            class="flex items-center gap-1.5 text-xs text-n-slate-11"
            @click="emit('exit')"
          >
            <span class="i-lucide-log-out size-3.5" />
            {{ t('GUIDED_SETUP.CONTINUE_LATER') }}
          </button>
          <span class="text-sm font-semibold tabular-nums text-n-slate-12">
            {{ progress }}%
          </span>
        </div>
        <div class="h-1.5 mt-2 overflow-hidden rounded-full bg-n-slate-3">
          <div
            class="h-full rounded-full bg-n-brand"
            :style="{ width: `${progress}%` }"
          />
        </div>
      </div>

      <div class="relative flex flex-col flex-1 min-h-0">
        <main
          ref="body"
          class="flex-1 min-h-0 overflow-y-auto"
          @scroll.passive="measure"
        >
          <div
            class="w-full max-w-4xl px-5 py-8 mx-auto md:px-10 md:py-12 compacta:py-5"
          >
            <header class="flex items-start gap-4 mb-8 compacta:mb-4">
              <span
                class="flex items-center justify-center size-12 shrink-0 rounded-control bg-glow-brand text-glow-core compacta:size-10"
              >
                <span class="size-6 compacta:size-5" :class="icon" />
              </span>
              <div class="min-w-0">
                <p v-if="eyebrow" class="text-xs text-n-slate-11">
                  {{ eyebrow }}
                </p>
                <h1
                  class="text-2xl font-semibold leading-tight tracking-tight md:text-3xl text-n-slate-12 compacta:md:text-2xl"
                >
                  {{ title }}
                </h1>
                <p
                  v-if="description"
                  class="max-w-2xl mt-2 text-sm leading-relaxed text-n-slate-11 md:text-base compacta:mt-1 compacta:md:text-sm"
                >
                  {{ description }}
                </p>
              </div>
            </header>
            <slot />
          </div>
        </main>
        <div
          aria-hidden="true"
          class="absolute inset-x-0 bottom-0 h-16 transition-opacity duration-300 pointer-events-none bg-gradient-to-t from-n-c3 to-transparent"
          :class="hasMore ? 'opacity-100' : 'opacity-0'"
        />
        <button
          type="button"
          :tabindex="hasMore ? 0 : -1"
          :aria-hidden="!hasMore"
          class="absolute flex items-center gap-1.5 px-3 py-1.5 text-xs font-medium -translate-x-1/2 border rounded-full shadow-sm bottom-3 left-1/2 border-n-weak bg-n-c3 text-n-slate-11 hover:text-n-slate-12 transition-all duration-300"
          :class="
            hasMore
              ? 'translate-y-0 opacity-100'
              : 'pointer-events-none translate-y-2 opacity-0'
          "
          @click="scrollMore"
        >
          {{ t('GUIDED_SETUP.SCROLL_HINT') }}
          <span
            class="i-lucide-chevron-down size-3.5 motion-safe:animate-bounce"
          />
        </button>
      </div>

      <slot name="footer" />
    </div>
  </div>
</template>
