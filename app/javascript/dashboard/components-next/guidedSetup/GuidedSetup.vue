<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Spinner from 'dashboard/components-next/spinner/Spinner.vue';
import GuidedSetupLayout from './GuidedSetupLayout.vue';
import GuidedSetupFooter from './GuidedSetupFooter.vue';
import GuidedSetupSavingOverlay from './GuidedSetupSavingOverlay.vue';
import GuidedSetupFinalOverlay from './GuidedSetupFinalOverlay.vue';
import { BLOCK_COMPONENTS, BLOCK_ICONS } from './blocks';
import { useGuidedSetup } from './useGuidedSetup';
import { REVIEW } from './helpers';

// "Cadastro guiado": the clinic's guided setup as a full-screen overlay over the app (no route of
// its own). It always reloads what is saved and opens on Clínica, or on `initialBlock` (a block
// id of helpers.BLOCK_IDS, from a checklist item). `close` when the manager leaves ("Continuar
// depois", nothing is lost: each block was saved on "Avançar") or, after "Concluir", on the final
// screen's "Abrir o painel" (the overview below reloads and hides the "Cadastro guiado" button).
const props = defineProps({
  initialBlock: { type: String, default: '' },
});
const emit = defineEmits(['close']);

const { t } = useI18n();
const {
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
} = useGuidedSetup();

const isLoading = ref(true);

const icon = computed(() =>
  state.unitEditing ? BLOCK_ICONS.units : BLOCK_ICONS[state.current]
);
const scrollKey = computed(
  () =>
    `${state.current}:${state.unitEditing ? state.unitEditing.index : '-'}:${header.value.title}`
);
const isFirst = computed(
  () => state.current === 'clinic' && !state.unitEditing
);
const isLast = computed(() => state.current === REVIEW);
const nextLabel = computed(() => {
  if (state.unitEditing) return t('GUIDED_SETUP.FOOTER.SAVE_UNIT');
  if (isLast.value) return t('GUIDED_SETUP.FOOTER.FINISH');
  return '';
});

const close = () => emit('close');

const selectBlock = id => {
  const block = blocks.value.find(item => item.id === id);
  if (block?.isUnlocked) goTo(id);
};

onMounted(async () => {
  try {
    await load(props.initialBlock);
    isLoading.value = false;
  } catch {
    useAlert(t('GUIDED_SETUP.LOAD_ERROR'));
    close();
  }
});
</script>

<template>
  <Teleport to="body">
    <div
      class="fixed inset-0 z-50 bg-n-background"
      role="dialog"
      aria-modal="true"
      :aria-label="t('GUIDED_SETUP.TITLE')"
    >
      <div
        v-if="isLoading"
        class="flex items-center justify-center h-full text-n-slate-11"
      >
        <Spinner />
      </div>
      <GuidedSetupLayout
        v-else
        :clinic-name="state.clinic.name"
        :blocks="blocks"
        :current-id="state.current === REVIEW ? '' : state.current"
        :progress="progress"
        :icon="icon"
        :eyebrow="header.eyebrow"
        :title="header.title"
        :description="header.description"
        :scroll-key="scrollKey"
        @select="selectBlock"
        @exit="close"
      >
        <component :is="BLOCK_COMPONENTS[state.current]" @exit="close" />
        <template #footer>
          <GuidedSetupFooter
            :show-back="!isFirst"
            :back-label="
              state.unitEditing ? t('GUIDED_SETUP.FOOTER.BACK_TO_UNITS') : ''
            "
            :next-label="nextLabel"
            :missing="missing"
            :is-saving="blocking.isSaving.value"
            :is-background-saving="queue.isSaving.value"
            :failure="queue.firstFailure.value"
            :is-last="isLast"
            @back="back"
            @next="advance"
          />
        </template>
      </GuidedSetupLayout>
      <GuidedSetupSavingOverlay
        v-if="blocking.isOverlayVisible.value"
        :progress="blocking.progress.value"
      />
      <GuidedSetupFinalOverlay
        v-if="state.final"
        :ready="state.final.ready"
        @open-panel="close"
      />
    </div>
  </Teleport>
</template>
