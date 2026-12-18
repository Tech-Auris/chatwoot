<script setup>
import { computed, onBeforeUnmount, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useEventListener } from '@vueuse/core';
import Button from 'dashboard/components-next/button/Button.vue';
import { useScreenTour } from 'dashboard/composables/useScreenTour';
import { useClinicWelcome } from 'dashboard/composables/useClinicWelcome';
import { findTourTarget, isTourSeen } from 'dashboard/helper/clinicTours';

// The screen tour card ("Ajuda desta tela"). No dark overlay: the step's element gets a ring and
// is scrolled into view, the card stays at the bottom of the screen. It opens by itself on the
// first visit of a route with a tour (after the welcome slides), and Esc closes it.
const { t } = useI18n();
const route = useRoute();
const {
  isOpen,
  total,
  index,
  currentStep,
  i18nKey,
  hasTour,
  open,
  close,
  next,
  previous,
} = useScreenTour();
const { isVisible: isWelcomeVisible } = useClinicWelcome();

const HIGHLIGHT = [
  'ring-2',
  'ring-n-brand',
  'ring-offset-2',
  'ring-offset-n-background',
];
const AUTO_OPEN_DELAY = 700;
const RETRY_DELAY = 500;
const MAX_TRIES = 20;

const text = field =>
  t(`CLINIC_TOUR.${i18nKey.value}.${currentStep.value.key}.${field}`);
const isLast = computed(() => index.value === total.value - 1);

let highlighted = null;
const clearHighlight = () => {
  highlighted?.classList.remove(...HIGHLIGHT);
  highlighted = null;
};
watch(currentStep, step => {
  clearHighlight();
  if (!step) return;
  highlighted = findTourTarget(step.target);
  highlighted?.classList.add(...HIGHLIGHT);
  highlighted?.scrollIntoView({ behavior: 'smooth', block: 'center' });
});

// First visit: wait for the page to render its targets and for any dialog (the guided setup) to
// close before opening.
let timer = null;
const isDialogOpen = () =>
  !!document.querySelector('dialog[open], [role="alertdialog"]');
const scheduleAutoOpen = (name, tries = 0) => {
  timer = setTimeout(
    () => {
      if (isDialogOpen() || !open(name)) {
        if (tries < MAX_TRIES) scheduleAutoOpen(name, tries + 1);
      }
    },
    tries ? RETRY_DELAY : AUTO_OPEN_DELAY
  );
};

watch(
  [() => route.name, isWelcomeVisible],
  ([name], [previousName] = []) => {
    clearTimeout(timer);
    if (name !== previousName) close();
    if (!hasTour(name) || isWelcomeVisible.value || isTourSeen(name)) return;
    scheduleAutoOpen(name);
  },
  { immediate: true }
);

useEventListener(document, 'keydown', event => {
  if (event.key === 'Escape' && isOpen.value) close();
});

onBeforeUnmount(() => {
  clearTimeout(timer);
  clearHighlight();
});
</script>

<template>
  <section
    v-if="isOpen && currentStep"
    role="dialog"
    :aria-label="text('TITLE')"
    class="fixed z-50 flex flex-col gap-2 p-4 -translate-x-1/2 shadow-lg bottom-6 left-1/2 w-[calc(100%-2rem)] max-w-[22rem] rounded-xl outline outline-1 outline-n-weak bg-n-alpha-3 backdrop-blur-[100px]"
  >
    <header class="flex items-start justify-between gap-3">
      <h3 class="text-sm font-semibold text-n-slate-12">{{ text('TITLE') }}</h3>
      <button
        type="button"
        class="i-lucide-x size-4 shrink-0 text-n-slate-11 hover:text-n-slate-12"
        :aria-label="t('CLINIC_TOUR.CLOSE')"
        @click="close"
      />
    </header>
    <p class="text-sm text-n-slate-11">{{ text('TEXT') }}</p>
    <footer class="flex items-center justify-between gap-2 pt-1">
      <span v-if="total > 1" class="text-xs tabular-nums text-n-slate-11">
        {{ t('CLINIC_TOUR.PROGRESS', { current: index + 1, total }) }}
      </span>
      <div class="flex gap-2 ltr:ml-auto rtl:mr-auto">
        <Button
          v-if="index > 0"
          :label="t('CLINIC_TOUR.PREVIOUS')"
          variant="faded"
          color="slate"
          size="sm"
          @click="previous"
        />
        <Button
          :label="isLast ? t('CLINIC_TOUR.DONE') : t('CLINIC_TOUR.NEXT')"
          size="sm"
          @click="next"
        />
      </div>
    </footer>
  </section>
</template>
