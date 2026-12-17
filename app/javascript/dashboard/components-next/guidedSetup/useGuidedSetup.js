import { computed, reactive, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import ClinicSetupAPI from 'dashboard/api/clinicSetup';
import ClinicUnitsAPI from 'dashboard/api/clinicUnits';
import { useSaveQueue } from './useSaveQueue';
import { useBlockingSave } from './useBlockingSave';
import {
  BLOCK_IDS,
  REVIEW,
  blockMissing,
  blockSummary,
  emptyUnit,
  indexOf,
  initiallyCompleted,
  isUnlocked,
  progressOf,
  startBlock,
  toClinicDraft,
  toUnitDraft,
  toUnitPayload,
  unitMissing,
  unitSlots,
} from './helpers';

// The guided setup's state, shared by every piece of the wizard (one copy for the app, like
// useClinicReadiness): the clinic draft, the unit slots, the completed blocks, where the
// wizard is and the two save mechanisms. GuidedSetup.vue mounts it; blocks read and change it.
//
// Extending a block (blocks 3–5 and the review are placeholders for the next story):
//   - its component goes in BLOCK_COMPONENTS (blocks.js);
//   - its "missing" and summary rules go in blockMissing / blockSummary (helpers.js);
//   - `setBlockHooks(id, { beforeAdvance, beforeBack })` (call it from the block's setup):
//     `beforeAdvance()` returns false to stay (e.g. a sub-screen or a confirm dialog) and may
//     `queue.enqueue(...)` its saves; `beforeBack()` returns true when it handled the back
//     (e.g. back from "Convênios" to "Particular");
//   - `setHeader({ title, description, eyebrow })` swaps the block header for a sub-screen;
//     both are cleared when the block changes.
const state = reactive({
  isLoaded: false,
  clinic: toClinicDraft(),
  plan: { units: 1, professionals: 1 },
  counts: {
    insurers: 0,
    price_tables: 0,
    procedures: 0,
    professionals: 0,
    private_only: false,
  },
  onboardingCompletedAt: null,
  slots: [null],
  completed: [],
  current: 'clinic',
  // The unit form: { index, draft } of the slot being edited.
  unitEditing: null,
  header: null,
});
const hooks = ref({});

let queue;
let blocking;

export function useGuidedSetup() {
  const { t } = useI18n();

  const alertFailure = (action, error) =>
    useAlert(
      error?.response?.data?.message || t('GUIDED_SETUP.SAVE_ERROR', { action })
    );
  queue ||= useSaveQueue({ onError: alertFailure });
  blocking ||= useBlockingSave({ onError: alertFailure });

  const goTo = id => {
    state.unitEditing = null;
    state.header = null;
    state.current = id;
  };

  const load = async requested => {
    state.isLoaded = false;
    const { data } = await ClinicSetupAPI.show();
    const { payload } = data;
    state.clinic = toClinicDraft(payload.clinic);
    state.plan = payload.plan;
    state.counts = payload.counts;
    state.onboardingCompletedAt = payload.onboarding_completed_at;
    state.slots = unitSlots(payload.units, payload.plan.units);
    state.completed = initiallyCompleted(state);
    hooks.value = {};
    goTo(startBlock(requested, state.slots));
    state.isLoaded = true;
  };

  const setBlockHooks = (id, blockHooks) => {
    hooks.value = { ...hooks.value, [id]: blockHooks };
  };
  const setHeader = header => {
    state.header = header;
  };

  const markCompleted = id => {
    if (!state.completed.includes(id)) state.completed.push(id);
  };

  /* ── Units ───────────────────────────────────────────────────────── */

  const openUnit = index => {
    state.header = null;
    state.unitEditing = {
      index,
      draft: state.slots[index]
        ? JSON.parse(JSON.stringify(state.slots[index]))
        : emptyUnit(),
    };
  };
  const closeUnit = () => {
    state.unitEditing = null;
  };

  // Saved at once (blocking): insurers, procedures and professionals point at the unit id.
  const saveUnit = async () => {
    const { index, draft } = state.unitEditing;
    const payload = toUnitPayload(draft);
    let saved;
    const ok = await blocking.run(
      t('GUIDED_SETUP.ACTIONS.UNIT'),
      async report => {
        report({
          phrase: t('GUIDED_SETUP.SAVING_OVERLAY.UNIT', { name: payload.name }),
          done: 0,
          total: 2,
        });
        const { data } = draft.id
          ? await ClinicUnitsAPI.update(draft.id, payload)
          : await ClinicUnitsAPI.create(payload);
        report({
          phrase: t('GUIDED_SETUP.SAVING_OVERLAY.HOURS'),
          done: 1,
          total: 2,
        });
        saved = data.payload;
      }
    );
    if (!ok) return;
    state.slots[index] = toUnitDraft(saved);
    closeUnit();
  };

  /* ── Navigation ──────────────────────────────────────────────────── */

  const complete = async onDone => {
    const ok = await blocking.run(
      t('GUIDED_SETUP.ACTIONS.FINISH'),
      async () => {
        if (!(await queue.drain()))
          throw new Error(t('GUIDED_SETUP.PENDING_SAVE'));
        await ClinicSetupAPI.complete();
        state.onboardingCompletedAt = Math.floor(Date.now() / 1000);
      }
    );
    if (!ok) return;
    useAlert(t('GUIDED_SETUP.COMPLETED'));
    onDone?.();
  };

  const advance = async ({ onComplete } = {}) => {
    if (state.unitEditing) {
      await saveUnit();
      return;
    }
    if (state.current === REVIEW) {
      await complete(onComplete);
      return;
    }
    const id = state.current;
    if (hooks.value[id]?.beforeAdvance?.() === false) return;
    if (id === 'clinic') {
      const clinic = { ...state.clinic };
      queue.enqueue('clinic', t('GUIDED_SETUP.ACTIONS.CLINIC'), () =>
        ClinicSetupAPI.update(clinic)
      );
    }
    markCompleted(id);
    const next = BLOCK_IDS[indexOf(id) + 1];
    goTo(next || REVIEW);
  };

  const back = () => {
    if (state.unitEditing) {
      closeUnit();
      return;
    }
    if (hooks.value[state.current]?.beforeBack?.()) return;
    const previous = BLOCK_IDS[indexOf(state.current) - 1];
    if (previous) goTo(previous);
  };

  /* ── What the shell shows ────────────────────────────────────────── */

  const blocks = computed(() =>
    BLOCK_IDS.map(id => ({
      id,
      title: t(`GUIDED_SETUP.BLOCKS.${id.toUpperCase()}.TITLE`),
      summary: blockSummary(id, state, t),
      isCompleted: state.completed.includes(id),
      isUnlocked: isUnlocked(id, state.completed, state.current),
    }))
  );

  const progress = computed(() => progressOf(state.completed, state.current));

  const missing = computed(() => {
    if (state.unitEditing) return unitMissing(state.unitEditing.draft, t);
    if (state.current === REVIEW) return '';
    return blockMissing(state.current, state, t);
  });

  const header = computed(() => {
    if (state.unitEditing) {
      const { index, draft } = state.unitEditing;
      return {
        eyebrow: t('GUIDED_SETUP.EYEBROW.UNIT', {
          index: index + 1,
          total: state.slots.length,
        }),
        title:
          draft.name.trim() ||
          t('GUIDED_SETUP.UNIT_FORM.TITLE_FALLBACK', { index: index + 1 }),
        description: t('GUIDED_SETUP.UNIT_FORM.DESCRIPTION'),
      };
    }
    const key = state.current.toUpperCase();
    const base = {
      eyebrow:
        state.current === REVIEW
          ? t('GUIDED_SETUP.EYEBROW.REVIEW')
          : t('GUIDED_SETUP.EYEBROW.BLOCK', {
              index: indexOf(state.current) + 1,
              total: BLOCK_IDS.length,
            }),
      title: t(`GUIDED_SETUP.BLOCKS.${key}.TITLE`),
      description: t(`GUIDED_SETUP.BLOCKS.${key}.DESCRIPTION`),
    };
    return { ...base, ...(state.header || {}) };
  });

  return {
    state,
    queue,
    blocking,
    blocks,
    progress,
    missing,
    header,
    load,
    goTo,
    advance,
    back,
    openUnit,
    closeUnit,
    saveUnit,
    markCompleted,
    setBlockHooks,
    setHeader,
  };
}
