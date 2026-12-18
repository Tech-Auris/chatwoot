import { computed, ref } from 'vue';

// A quick save doesn't flash a full screen: the "Organizando a sua clínica" overlay only shows
// when the save takes longer than this (the Dashboard's ATRASO_MS).
export const OVERLAY_DELAY_MS = 600;

// Blocking saves of the guided setup ("Salvar unidade", "Concluir"): the footer button spins at
// once and, past OVERLAY_DELAY_MS, GuidedSetupSavingOverlay covers the screen with the current
// step (`report({ phrase, done, total })`).
//
//   const saving = useBlockingSave({ onError });
//   const ok = await saving.run(t('…ACTIONS.UNIT'), async report => {
//     report({ phrase: t('…SAVING_OVERLAY.UNIT', { name }), done: 0, total: 1 });
//     await api.update(...);
//   });
export function useBlockingSave({ onError } = {}) {
  const isSaving = ref(false);
  const isOverlayVisible = ref(false);
  const progress = ref(null);

  const run = async (action, task) => {
    isSaving.value = true;
    progress.value = null;
    const timer = setTimeout(() => {
      isOverlayVisible.value = true;
    }, OVERLAY_DELAY_MS);
    try {
      await task(step => {
        progress.value = step;
      });
      return true;
    } catch (error) {
      onError?.(action, error);
      return false;
    } finally {
      clearTimeout(timer);
      isOverlayVisible.value = false;
      progress.value = null;
      isSaving.value = false;
    }
  };

  return {
    run,
    isSaving: computed(() => isSaving.value),
    isOverlayVisible: computed(() => isOverlayVisible.value),
    progress: computed(() => progress.value),
  };
}
