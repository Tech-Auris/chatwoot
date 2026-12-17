import { computed, ref } from 'vue';

// Background saves of the guided setup: the manager moves on while the saves run one after the
// other, in the order they were asked for (a block's data before what points at it). A failed
// save stays listed until "Tentar de novo"; `drain()` waits for the queue (the review's
// "Concluir" does it and refuses to finish with a failure left).
//
//   const queue = useSaveQueue();
//   queue.enqueue('clinic', t('GUIDED_SETUP.ACTIONS.CLINIC'), () => api.update(...));
//   queue.pending.value      // saves still running (footer: "Salvando em segundo plano…")
//   queue.firstFailure.value // { key, action, retry } (footer: "Não foi possível …")
//   await queue.drain();     // true when nothing failed
//
// `onError(action, error)` (optional) is called on each failure, e.g. to show an alert.
export function useSaveQueue({ onError } = {}) {
  let chain = Promise.resolve();
  const pending = ref(0);
  const failures = ref({});

  const enqueue = (key, action, task) => {
    pending.value += 1;
    // A new attempt replaces the one that failed.
    const { [key]: _replaced, ...others } = failures.value;
    failures.value = others;
    chain = chain.then(async () => {
      try {
        await task();
      } catch (error) {
        onError?.(action, error);
        failures.value = {
          ...failures.value,
          [key]: { key, action, retry: () => enqueue(key, action, task) },
        };
      } finally {
        pending.value -= 1;
      }
    });
    return chain;
  };

  const drain = async () => {
    await chain;
    return Object.keys(failures.value).length === 0;
  };

  return {
    enqueue,
    drain,
    pending: computed(() => pending.value),
    isSaving: computed(() => pending.value > 0),
    failures: computed(() => Object.values(failures.value)),
    firstFailure: computed(() => Object.values(failures.value)[0] || null),
  };
}
