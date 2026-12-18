<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CatalogDialog from '../parts/CatalogDialog.vue';
import CatalogTable from '../parts/CatalogTable.vue';
import ProcedureForm from './ProcedureForm.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import {
  categoryLabel,
  clone,
  emptyProcedure,
  procedureMissing,
  isProcedureComplete,
  procedurePriceLabel,
  unitNames,
  upsertByKey,
} from '../catalog';

// Block 4: the procedures, one at a time (table + modal). "Salvar e cadastrar outro" keeps the
// category and units of the last one. "Avançar" asks "Falta algum procedimento?" first; both
// answers save the block in the background.
const { t } = useI18n();
const { state, unitOptions, setBlockHooks, saveProcedures, finishBlock } =
  useGuidedSetup();
const draft = ref(null);
const last = ref(null);
const moreDialog = ref(null);

const procedures = computed(() => state.catalog.procedures);
const isMultiUnit = computed(() => unitOptions.value.length > 1);
const isExisting = computed(
  () =>
    !!draft.value && procedures.value.some(item => item.key === draft.value.key)
);
const missing = computed(() =>
  draft.value ? procedureMissing(draft.value, procedures.value, t) : ''
);

const openNew = () => {
  const units =
    last.value?.unit_ids ||
    (unitOptions.value.length === 1 ? [unitOptions.value[0].id] : []);
  draft.value = emptyProcedure(last.value?.category, units);
};
const open = key => {
  draft.value = clone(procedures.value.find(item => item.key === key));
};
const save = another => {
  const saved = draft.value;
  if (saved.requires_professional) saved.coverages = [];
  upsertByKey(state.catalog.procedures, saved);
  last.value = { category: saved.category, unit_ids: saved.unit_ids };
  draft.value = another ? emptyProcedure(saved.category, saved.unit_ids) : null;
};
const remove = key => {
  state.catalog.procedures = procedures.value.filter(item => item.key !== key);
};

setBlockHooks('procedures', {
  beforeAdvance: () => {
    moreDialog.value.open();
    return false;
  },
});
const addMore = () => {
  saveProcedures();
  moreDialog.value.close();
  openNew();
};
const proceed = () => {
  saveProcedures();
  moreDialog.value.close();
  finishBlock('procedures');
};

const insurersCell = procedure => {
  if (procedure.requires_professional)
    return {
      text: t('GUIDED_SETUP.PROCEDURES_STEP.BY_PROFESSIONAL'),
      muted: true,
    };
  if (procedure.coverages.length)
    return {
      text: t(
        'GUIDED_SETUP.PROCEDURES_STEP.PLANS_COUNT',
        procedure.coverages.length
      ),
      badge: true,
    };
  return { text: t('GUIDED_SETUP.PROCEDURES_STEP.PRIVATE_ONLY'), muted: true };
};

const columns = computed(() => [
  {
    label: t('GUIDED_SETUP.PROCEDURES_STEP.COLUMN_PROCEDURE'),
    icon: 'i-lucide-stethoscope',
    class: 'w-[36%]',
  },
  {
    label: t('GUIDED_SETUP.PROCEDURES_STEP.COLUMN_CATEGORY'),
    icon: 'i-lucide-folder-open',
    class: 'w-[19%]',
  },
  {
    label: t('GUIDED_SETUP.PROCEDURES_STEP.COLUMN_PRIVATE'),
    icon: 'i-lucide-wallet',
    class: 'w-[17%]',
  },
  {
    label: t('GUIDED_SETUP.PROCEDURES_STEP.COLUMN_INSURERS'),
    icon: 'i-lucide-shield-check',
  },
]);
const rows = computed(() =>
  procedures.value.map(procedure => ({
    key: procedure.key,
    name: procedure.name,
    incomplete: !isProcedureComplete(procedure),
    detail: [
      procedure.ai_bookable && !procedure.on_request
        ? t('GUIDED_SETUP.PROCEDURES_STEP.BOOKABLE')
        : t('GUIDED_SETUP.PROCEDURES_STEP.NOT_BOOKABLE'),
      procedure.requires_professional &&
        t('GUIDED_SETUP.PROCEDURES_STEP.WITH_PROFESSIONAL'),
      isMultiUnit.value && unitNames(procedure.unit_ids, unitOptions.value, t),
    ]
      .filter(Boolean)
      .join(' · '),
    cells: [
      { text: categoryLabel(procedure, state.catalog.kinds), muted: true },
      { text: procedurePriceLabel(procedure, t) },
      insurersCell(procedure),
    ],
  }))
);
</script>

<template>
  <div class="flex flex-col gap-4">
    <CatalogTable
      :columns="columns"
      :rows="rows"
      :count="
        procedures.length
          ? t('GUIDED_SETUP.PROCEDURES_STEP.COUNT', procedures.length)
          : t('GUIDED_SETUP.PROCEDURES_STEP.NONE')
      "
      :note="t('GUIDED_SETUP.PROCEDURES_STEP.NOTE')"
      :new-label="t('GUIDED_SETUP.PROCEDURES_STEP.NEW')"
      @open="open"
      @remove="remove"
      @new="openNew"
    />

    <CatalogDialog
      v-if="draft"
      width="2xl"
      :title="
        isExisting ? draft.name : t('GUIDED_SETUP.PROCEDURES_STEP.DIALOG_NEW')
      "
      :description="t('GUIDED_SETUP.PROCEDURES_STEP.DIALOG_DESCRIPTION')"
      :missing="missing"
      :save-label="t('GUIDED_SETUP.PROCEDURES_STEP.SAVE')"
      :show-save-another="!isExisting"
      @save="save(false)"
      @save-another="save(true)"
      @cancel="draft = null"
    >
      <ProcedureForm v-model="draft" />
    </CatalogDialog>

    <Dialog
      ref="moreDialog"
      width="md"
      :title="t('GUIDED_SETUP.PROCEDURES_STEP.MORE_TITLE')"
      :description="t('GUIDED_SETUP.PROCEDURES_STEP.MORE_TEXT')"
    >
      <template #footer>
        <div class="flex flex-wrap justify-end gap-2">
          <Button
            type="button"
            variant="outline"
            color="slate"
            :label="t('GUIDED_SETUP.PROCEDURES_STEP.MORE_ADD')"
            @click="addMore"
          />
          <Button
            type="button"
            :label="t('GUIDED_SETUP.PROCEDURES_STEP.MORE_ADVANCE')"
            @click="proceed"
          />
        </div>
      </template>
    </Dialog>
  </div>
</template>
