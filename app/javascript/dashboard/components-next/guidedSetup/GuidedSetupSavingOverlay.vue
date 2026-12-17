<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';

// The blocking save screen ("Organizando a sua clínica"), over the whole app on the brand's dark
// glow stage. Shown by useBlockingSave only when the save takes longer than OVERLAY_DELAY_MS.
const props = defineProps({
  // { phrase, done, total } reported by the save; null = "Preparando o cadastro".
  progress: { type: Object, default: null },
});

const { t } = useI18n();
const globalConfig = useMapGetter('globalConfig/get');

const phrase = computed(
  () => `${props.progress?.phrase || t('GUIDED_SETUP.SAVING_OVERLAY.DEFAULT')}…`
);
const percent = computed(() =>
  props.progress?.total
    ? Math.min(
        100,
        Math.round(((props.progress.done || 0) / props.progress.total) * 100)
      )
    : null
);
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
        {{ t('GUIDED_SETUP.SAVING_OVERLAY.EYEBROW') }}
      </p>
      <p
        class="flex items-start gap-3 mt-2 text-2xl font-semibold leading-snug font-display"
      >
        <span
          class="i-lucide-loader-circle mt-1.5 size-5 shrink-0 animate-spin motion-reduce:animate-none"
        />
        <span>
          {{ phrase }}
        </span>
      </p>
      <p class="mt-3 text-sm opacity-80">
        {{ t('GUIDED_SETUP.SAVING_OVERLAY.TEXT') }}
      </p>
      <div v-if="percent !== null" class="mt-6">
        <div
          role="progressbar"
          :aria-valuenow="percent"
          aria-valuemin="0"
          aria-valuemax="100"
          :aria-label="t('GUIDED_SETUP.SAVING_OVERLAY.PROGRESS_LABEL')"
          class="relative h-2 rounded-full bg-white/10"
        >
          <!-- The width is the only dynamic value: an inline style, as in BillingMeter.vue -->
          <div
            class="relative h-full transition-all duration-500 rounded-full bg-glow-fill"
            :style="{ width: `${Math.max(percent, 4)}%` }"
          >
            <span
              class="absolute rounded-full -right-1.5 -top-0.5 size-3 bg-white shadow-glow"
            />
          </div>
        </div>
        <p class="mt-2 text-xs text-right tabular-nums opacity-70">
          {{ percent }}%
        </p>
      </div>
    </div>
  </div>
</template>
