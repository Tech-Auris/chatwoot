<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import TagInput from 'dashboard/components-next/taginput/TagInput.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import { FIELD_HELP_KEYS } from 'dashboard/components-next/fieldHelp/fieldHelpKeys';
import CatalogDialog from '../parts/CatalogDialog.vue';
import CatalogQuestion from '../parts/CatalogQuestion.vue';
import CatalogTable from '../parts/CatalogTable.vue';
import UnitsPicker from '../parts/UnitsPicker.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import {
  INSURER_NAME_MAX,
  INSURER_NOTE_MAX,
  clone,
  emptyInsurer,
  insurerMissing,
  unitNames,
  upsertByKey,
} from '../catalog';

// Block 3, sub-screen "Convênios": the insurers, each with the plans taken (or "Aceita todos os
// planos"), a note and the units. "Não, avançar" with no insurer = the clinic is private only.
const { t } = useI18n();
const { state, unitOptions, advance } = useGuidedSetup();
const draft = ref(null);

const insurers = computed(() => state.catalog.insurers);
const isMultiUnit = computed(() => unitOptions.value.length > 1);
const fixedUnits = () =>
  unitOptions.value.length === 1 ? [unitOptions.value[0].id] : [];
const isExisting = computed(
  () =>
    !!draft.value && insurers.value.some(item => item.key === draft.value.key)
);
const missing = computed(() =>
  draft.value ? insurerMissing(draft.value, insurers.value, t) : ''
);

const openNew = () => {
  draft.value = emptyInsurer(fixedUnits());
};
const open = key => {
  draft.value = clone(insurers.value.find(item => item.key === key));
};
const save = another => {
  upsertByKey(state.catalog.insurers, draft.value);
  draft.value = another ? emptyInsurer(draft.value.unit_ids) : null;
};
const remove = key => {
  state.catalog.insurers = insurers.value.filter(item => item.key !== key);
};

const columns = computed(() => [
  {
    label: t('GUIDED_SETUP.INSURERS_STEP.COLUMN_OPERATOR'),
    icon: 'i-lucide-shield-check',
    class: 'w-[45%]',
  },
  { label: t('GUIDED_SETUP.INSURERS_STEP.COLUMN_PLANS') },
  ...(isMultiUnit.value
    ? [{ label: t('GUIDED_SETUP.INSURERS_STEP.COLUMN_UNITS') }]
    : []),
]);
const rows = computed(() =>
  insurers.value.map(insurer => ({
    key: insurer.key,
    name: insurer.name,
    detail: insurer.notes.trim(),
    cells: [
      insurer.all_plans
        ? { text: t('GUIDED_SETUP.INSURERS_STEP.ALL_PLANS_BADGE'), badge: true }
        : {
            text: t(
              'GUIDED_SETUP.INSURERS_STEP.PLANS_COUNT',
              insurer.plans.length
            ),
          },
      ...(isMultiUnit.value
        ? [
            {
              text: unitNames(insurer.unit_ids, unitOptions.value, t),
              muted: true,
            },
          ]
        : []),
    ],
  }))
);
</script>

<template>
  <div class="flex flex-col gap-4">
    <CatalogQuestion
      v-if="!insurers.length"
      :title="t('GUIDED_SETUP.INSURERS_STEP.QUESTION')"
      :note="t('GUIDED_SETUP.INSURERS_STEP.QUESTION_NOTE')"
      :yes-label="t('GUIDED_SETUP.INSURERS_STEP.YES')"
      icon="i-lucide-shield-check"
      @yes="openNew"
      @no="advance()"
    />
    <CatalogTable
      v-else
      :columns="columns"
      :rows="rows"
      :count="t('GUIDED_SETUP.INSURERS_STEP.COUNT', insurers.length)"
      :note="t('GUIDED_SETUP.INSURERS_STEP.NOTE')"
      :new-label="t('GUIDED_SETUP.INSURERS_STEP.NEW')"
      @open="open"
      @remove="remove"
      @new="openNew"
    />

    <CatalogDialog
      v-if="draft"
      :title="
        isExisting ? draft.name : t('GUIDED_SETUP.INSURERS_STEP.DIALOG_NEW')
      "
      :description="t('GUIDED_SETUP.INSURERS_STEP.DIALOG_DESCRIPTION')"
      :missing="missing"
      :save-label="t('GUIDED_SETUP.INSURERS_STEP.SAVE')"
      :show-save-another="!isExisting"
      @save="save(false)"
      @save-another="save(true)"
      @cancel="draft = null"
    >
      <div class="flex flex-col gap-5">
        <Input
          v-model="draft.name"
          autofocus
          :maxlength="INSURER_NAME_MAX"
          :label="`${t('GUIDED_SETUP.INSURERS_STEP.NAME')} *`"
          :placeholder="t('GUIDED_SETUP.INSURERS_STEP.NAME_PLACEHOLDER')"
        />
        <div class="flex flex-col gap-2">
          <div class="flex items-center justify-between gap-2">
            <FieldHelpLabel
              :label="`${t('GUIDED_SETUP.INSURERS_STEP.PLANS')} *`"
              :help-key="FIELD_HELP_KEYS.SETUP.PLANS"
            />
            <Button
              type="button"
              size="sm"
              :variant="draft.all_plans ? 'solid' : 'outline'"
              :color="draft.all_plans ? 'blue' : 'slate'"
              :icon="draft.all_plans ? 'i-lucide-check' : ''"
              :aria-pressed="draft.all_plans"
              :label="t('GUIDED_SETUP.INSURERS_STEP.ALL_PLANS')"
              @click="draft.all_plans = !draft.all_plans"
            />
          </div>
          <p v-if="draft.all_plans" class="mb-0 text-xs text-n-slate-11">
            {{ t('GUIDED_SETUP.INSURERS_STEP.ALL_PLANS_NOTE') }}
          </p>
          <template v-else>
            <div
              class="px-3 py-2 border rounded-lg border-n-weak bg-n-alpha-black2"
            >
              <TagInput
                v-model="draft.plans"
                :placeholder="t('GUIDED_SETUP.INSURERS_STEP.PLANS_PLACEHOLDER')"
              />
            </div>
            <p class="mb-0 text-xs text-n-slate-11">
              {{ t('GUIDED_SETUP.INSURERS_STEP.PLANS_HINT') }}
            </p>
          </template>
        </div>
        <div class="flex flex-col gap-1">
          <label class="flex items-center gap-2 text-sm text-n-slate-12">
            <Switch v-model="draft.all_procedures" />
            {{ t('GUIDED_SETUP.INSURERS_STEP.ALL_PROCEDURES') }}
          </label>
          <p class="mb-0 text-xs text-n-slate-11">
            {{ t('GUIDED_SETUP.INSURERS_STEP.ALL_PROCEDURES_NOTE') }}
          </p>
        </div>
        <div class="flex flex-col gap-1">
          <FieldHelpLabel
            for="guided-setup-insurer-note"
            :label="t('GUIDED_SETUP.INSURERS_STEP.NOTE_LABEL')"
            :help-key="FIELD_HELP_KEYS.SETUP.INSURER_NOTE"
          />
          <Input
            id="guided-setup-insurer-note"
            v-model="draft.notes"
            :maxlength="INSURER_NOTE_MAX"
            :placeholder="t('GUIDED_SETUP.INSURERS_STEP.NOTE_PLACEHOLDER')"
          />
          <p class="mb-0 text-right text-2xs tabular-nums text-n-slate-11">
            {{ draft.notes.length }}/{{ INSURER_NOTE_MAX }}
          </p>
        </div>
        <UnitsPicker
          v-if="isMultiUnit"
          v-model="draft.unit_ids"
          :units="unitOptions"
          :label="t('GUIDED_SETUP.INSURERS_STEP.UNITS')"
        />
      </div>
    </CatalogDialog>
  </div>
</template>
