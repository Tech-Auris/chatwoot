<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import { FIELD_HELP_KEYS } from 'dashboard/components-next/fieldHelp/fieldHelpKeys';
import CatalogDialog from '../parts/CatalogDialog.vue';
import CatalogQuestion from '../parts/CatalogQuestion.vue';
import CatalogTable from '../parts/CatalogTable.vue';
import UnitsPicker from '../parts/UnitsPicker.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import {
  DEFAULT_TABLE,
  TABLE_NAME_MAX,
  clone,
  emptyTable,
  tableMissing,
  unitNames,
  upsertByKey,
} from '../catalog';

// Block 3, sub-screen "Particular": every unit already takes private patients; here the clinic
// lists its other price tables (social, card, discount). Only the name and the units: the price of
// each procedure in a table goes in block 4. A removed table is deactivated on save.
const { t } = useI18n();
const { state, unitOptions, advance } = useGuidedSetup();
const draft = ref(null);

const tables = computed(() => state.catalog.tables);
const isMultiUnit = computed(() => unitOptions.value.length > 1);
const fixedUnits = () =>
  unitOptions.value.length === 1 ? [unitOptions.value[0].id] : [];
const isExisting = computed(
  () => !!draft.value && tables.value.some(item => item.key === draft.value.key)
);
const missing = computed(() =>
  draft.value ? tableMissing(draft.value, tables.value, t) : ''
);

const openNew = () => {
  draft.value = emptyTable(fixedUnits());
};
const open = key => {
  draft.value = clone(tables.value.find(item => item.key === key));
};
const save = another => {
  upsertByKey(state.catalog.tables, draft.value);
  draft.value = another ? emptyTable(draft.value.unit_ids) : null;
};
const remove = key => {
  state.catalog.tables = tables.value.filter(item => item.key !== key);
};

const unitsCell = ids =>
  isMultiUnit.value
    ? [{ text: unitNames(ids, unitOptions.value, t), muted: true }]
    : [];
const columns = computed(() => [
  {
    label: t('GUIDED_SETUP.PRICE_TABLES.COLUMN_TABLE'),
    icon: 'i-lucide-badge-percent',
    class: 'w-[55%]',
  },
  ...(isMultiUnit.value
    ? [{ label: t('GUIDED_SETUP.PRICE_TABLES.COLUMN_UNITS') }]
    : []),
]);
const rows = computed(() => [
  {
    key: 'particular',
    name: DEFAULT_TABLE,
    detail: t('GUIDED_SETUP.PRICE_TABLES.DEFAULT_DETAIL'),
    fixed: true,
    cells: isMultiUnit.value
      ? [{ text: t('GUIDED_SETUP.ALL_UNITS'), muted: true }]
      : [],
  },
  ...tables.value.map(table => ({
    key: table.key,
    name: table.name,
    cells: unitsCell(table.unit_ids),
  })),
]);
</script>

<template>
  <div class="flex flex-col gap-4">
    <template v-if="!tables.length">
      <div
        class="flex items-start gap-3 p-4 border rounded-card border-n-success/40 bg-n-solid-1"
      >
        <span
          class="flex items-center justify-center size-9 shrink-0 rounded-control bg-n-success/10 text-n-success"
        >
          <span class="i-lucide-check size-4" />
        </span>
        <div>
          <p class="mb-0 text-sm font-medium text-n-slate-12">
            {{ t('GUIDED_SETUP.PARTICULAR.REGISTERED_TITLE') }}
          </p>
          <p class="mt-0.5 mb-0 text-xs text-n-slate-11">
            {{ t('GUIDED_SETUP.PARTICULAR.REGISTERED_TEXT') }}
          </p>
        </div>
      </div>
      <CatalogQuestion
        :title="t('GUIDED_SETUP.PARTICULAR.QUESTION')"
        :note="t('GUIDED_SETUP.PARTICULAR.QUESTION_NOTE')"
        :yes-label="t('GUIDED_SETUP.PARTICULAR.YES')"
        icon="i-lucide-badge-percent"
        @yes="openNew"
        @no="advance()"
      />
    </template>
    <CatalogTable
      v-else
      :columns="columns"
      :rows="rows"
      :count="t('GUIDED_SETUP.PRICE_TABLES.COUNT', tables.length + 1)"
      :note="t('GUIDED_SETUP.PRICE_TABLES.NOTE')"
      :new-label="t('GUIDED_SETUP.PRICE_TABLES.NEW')"
      @open="open"
      @remove="remove"
      @new="openNew"
    />

    <CatalogDialog
      v-if="draft"
      :title="
        isExisting ? draft.name : t('GUIDED_SETUP.PRICE_TABLES.DIALOG_NEW')
      "
      :description="t('GUIDED_SETUP.PRICE_TABLES.DIALOG_DESCRIPTION')"
      :missing="missing"
      :save-label="t('GUIDED_SETUP.PRICE_TABLES.SAVE')"
      :show-save-another="!isExisting"
      @save="save(false)"
      @save-another="save(true)"
      @cancel="draft = null"
    >
      <div class="flex flex-col gap-5">
        <div class="flex flex-col gap-1">
          <FieldHelpLabel
            for="guided-setup-table-name"
            :label="`${t('GUIDED_SETUP.PRICE_TABLES.NAME')} *`"
            :help-key="FIELD_HELP_KEYS.SETUP.PRICE_TABLE"
          />
          <Input
            id="guided-setup-table-name"
            v-model="draft.name"
            autofocus
            :maxlength="TABLE_NAME_MAX"
            :placeholder="t('GUIDED_SETUP.PRICE_TABLES.NAME_PLACEHOLDER')"
          />
        </div>
        <UnitsPicker
          v-if="isMultiUnit"
          v-model="draft.unit_ids"
          :units="unitOptions"
          :label="t('GUIDED_SETUP.PRICE_TABLES.UNITS')"
        />
      </div>
    </CatalogDialog>
  </div>
</template>
