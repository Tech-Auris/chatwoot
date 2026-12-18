<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import CatalogDialog from '../parts/CatalogDialog.vue';
import ProfessionalForm from './ProfessionalForm.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import {
  clone,
  emptyProfessional,
  isProfessionalComplete,
  professionalDisplayName,
  professionalMissing,
  unitNames,
  unlinkedProfessionals,
} from '../catalog';

// Block 5: one row per professional plus an empty one while the plan allows more. The name opens
// the data (the only required part); Convênios and Procedimentos open their sections once the
// professional is valid. "Salvar profissional" saves it in the background. Before leaving, a
// professional without procedure (or without insurer, when the clinic takes insurers) is warned.
const { t } = useI18n();
const { state, unitOptions, setBlockHooks, saveProfessional, finishBlock } =
  useGuidedSetup();
// { index, section, draft }
const editing = ref(null);
const unlinked = ref([]);
const unlinkedDialog = ref(null);

const professionals = computed(() => state.catalog.professionals);
const limit = computed(() =>
  Math.max(state.plan.professionals || 1, professionals.value.length, 1)
);
const rows = computed(() => [
  ...professionals.value,
  ...(professionals.value.length < limit.value ? [null] : []),
]);

const open = (index, section) => {
  const existing = professionals.value[index];
  const units =
    unitOptions.value.length === 1 ? [unitOptions.value[0].id] : [];
  editing.value = {
    index,
    section,
    draft: existing ? clone(existing) : emptyProfessional(units),
  };
};
const save = () => {
  saveProfessional(editing.value.draft);
  editing.value = null;
};

const name = professional => professionalDisplayName(professional, t);
const detail = professional =>
  [
    professional.specialties.join(', '),
    unitNames(professional.unit_ids, unitOptions.value, t),
  ]
    .filter(Boolean)
    .join(' · ');

const dialogTitle = computed(() => {
  const { index, section, draft } = editing.value;
  const base =
    name(draft) ||
    (index < professionals.value.length
      ? t('GUIDED_SETUP.PROFESSIONALS_STEP.SLOT', { index: index + 1 })
      : t('GUIDED_SETUP.PROFESSIONALS_STEP.DIALOG_NEW'));
  if (section === 'insurers')
    return t('GUIDED_SETUP.PROFESSIONALS_STEP.DIALOG_INSURERS_OF', {
      name: base,
    });
  if (section === 'procedures')
    return t('GUIDED_SETUP.PROFESSIONALS_STEP.DIALOG_PROCEDURES_OF', {
      name: base,
    });
  return base;
});
const DESCRIPTIONS = {
  data: 'DESCRIPTION_DATA',
  insurers: 'DESCRIPTION_INSURERS',
  procedures: 'DESCRIPTION_PROCEDURES',
};

setBlockHooks('professionals', {
  beforeAdvance: () => {
    unlinked.value = unlinkedProfessionals(state.catalog);
    if (!unlinked.value.length) return true;
    unlinkedDialog.value.open();
    return false;
  },
});
const missingText = item =>
  t('GUIDED_SETUP.PROFESSIONALS_STEP.UNLINKED_MISSING', {
    items: item.missing
      .map(key =>
        t(`GUIDED_SETUP.PROFESSIONALS_STEP.UNLINKED_ITEMS.${key.toUpperCase()}`)
      )
      .join(t('GUIDED_SETUP.PROFESSIONALS_STEP.AND')),
  });
const advanceAnyway = () => {
  unlinkedDialog.value.close();
  finishBlock('professionals');
};
const linkNow = () => {
  const [first] = unlinked.value;
  unlinkedDialog.value.close();
  open(first.index, first.missing[0]);
};
</script>

<template>
  <div class="flex flex-col gap-3">
    <div
      class="flex items-center justify-between gap-3 px-4 py-3 border rounded-card border-n-weak bg-n-solid-1"
    >
      <p class="mb-0 text-sm font-semibold tabular-nums text-n-slate-12">
        {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.COUNT', professionals.length) }}
      </p>
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.LIMIT', { limit }) }}
      </p>
    </div>

    <div class="overflow-x-auto border rounded-card border-n-weak bg-n-solid-1">
      <table class="w-full text-sm table-fixed">
        <thead>
          <tr class="border-b border-n-weak">
            <th
              class="w-[42%] px-3 py-2.5 text-xs font-medium text-left uppercase text-n-slate-11"
            >
              <span class="flex items-center gap-1.5">
                <span class="i-lucide-user-round size-3.5" />
                {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.COLUMN_PROFESSIONAL') }}
              </span>
            </th>
            <th
              class="w-[28%] px-3 py-2.5 text-xs font-medium text-left uppercase text-n-slate-11"
            >
              <span class="flex items-center gap-1.5">
                <span class="i-lucide-shield-check size-3.5" />
                {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.COLUMN_INSURERS') }}
              </span>
            </th>
            <th
              class="px-3 py-2.5 text-xs font-medium text-left uppercase text-n-slate-11"
            >
              <span class="flex items-center gap-1.5">
                <span class="i-lucide-stethoscope size-3.5" />
                {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.COLUMN_PROCEDURES') }}
              </span>
            </th>
          </tr>
        </thead>
        <tbody>
          <tr
            v-for="(professional, index) in rows"
            :key="professional?.key || 'new'"
            class="border-b last:border-b-0 border-n-weak"
          >
            <td class="p-1.5 align-middle">
              <button
                type="button"
                class="flex items-center w-full gap-3 px-2 py-1.5 text-left transition-colors rounded-control hover:bg-n-alpha-1"
                @click="open(index, 'data')"
              >
                <span
                  class="flex items-center justify-center size-9 shrink-0 rounded-control"
                  :class="
                    professional && isProfessionalComplete(professional)
                      ? 'bg-n-success/10 text-n-success'
                      : 'bg-n-blue-2 text-n-blue-11'
                  "
                >
                  <span
                    class="size-4"
                    :class="
                      professional && isProfessionalComplete(professional)
                        ? 'i-lucide-check'
                        : 'i-lucide-plus'
                    "
                  />
                </span>
                <span class="min-w-0">
                  <span class="block text-2xs text-n-slate-11">
                    {{
                      t('GUIDED_SETUP.PROFESSIONALS_STEP.SLOT', {
                        index: index + 1,
                      })
                    }}
                  </span>
                  <span
                    class="block text-sm font-medium truncate text-n-slate-12"
                  >
                    {{
                      professional
                        ? name(professional) ||
                          t('GUIDED_SETUP.PROFESSIONALS_STEP.NO_NAME')
                        : t('GUIDED_SETUP.PROFESSIONALS_STEP.NEW')
                    }}
                  </span>
                  <span
                    v-if="professional && detail(professional)"
                    class="block text-xs truncate text-n-slate-11"
                  >
                    {{ detail(professional) }}
                  </span>
                </span>
              </button>
            </td>
            <td
              v-for="section in ['insurers', 'procedures']"
              :key="section"
              class="p-1.5 align-middle"
            >
              <button
                v-if="professional && isProfessionalComplete(professional)"
                type="button"
                class="flex items-center w-full gap-1.5 px-2 py-1.5 text-xs font-medium text-left rounded-control hover:bg-n-alpha-1"
                @click="open(index, section)"
              >
                <span
                  v-if="professional[section].length"
                  class="inline-flex px-2 py-0.5 rounded-md tabular-nums bg-n-alpha-2 text-n-slate-12"
                >
                  {{
                    t(
                      `GUIDED_SETUP.PROFESSIONALS_STEP.${section.toUpperCase()}_COUNT`,
                      professional[section].length
                    )
                  }}
                </span>
                <template v-else>
                  <span class="i-lucide-plus size-3.5 text-n-blue-11" />
                  <span class="text-n-blue-11">
                    {{
                      t(
                        `GUIDED_SETUP.PROFESSIONALS_STEP.LINK_${section.toUpperCase()}`
                      )
                    }}
                  </span>
                </template>
              </button>
              <span v-else class="px-2 text-xs text-n-slate-11">
                {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.REGISTER_FIRST') }}
              </span>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
    <p class="mb-0 text-xs text-n-slate-11">
      {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.FOOTNOTE') }}
    </p>

    <CatalogDialog
      v-if="editing"
      width="3xl"
      :title="dialogTitle"
      :description="
        t(`GUIDED_SETUP.PROFESSIONALS_STEP.${DESCRIPTIONS[editing.section]}`)
      "
      :missing="
        editing.section === 'data' ? professionalMissing(editing.draft, t) : ''
      "
      :save-label="t('GUIDED_SETUP.PROFESSIONALS_STEP.SAVE')"
      @save="save"
      @cancel="editing = null"
    >
      <ProfessionalForm v-model="editing.draft" :section="editing.section" />
    </CatalogDialog>

    <Dialog
      ref="unlinkedDialog"
      width="md"
      :title="
        t('GUIDED_SETUP.PROFESSIONALS_STEP.UNLINKED_TITLE', unlinked.length)
      "
      :description="t('GUIDED_SETUP.PROFESSIONALS_STEP.UNLINKED_TEXT')"
    >
      <ul class="m-0 p-0 list-none flex flex-col gap-1.5 text-sm">
        <li
          v-for="item in unlinked"
          :key="item.professional.key"
          class="flex items-center justify-between gap-3 px-3 py-2 border rounded-control border-n-weak"
        >
          <span class="font-medium truncate text-n-slate-12">
            {{
              name(item.professional) ||
              t('GUIDED_SETUP.PROFESSIONALS_STEP.SLOT', {
                index: item.index + 1,
              })
            }}
          </span>
          <span class="text-xs shrink-0 text-n-slate-11">
            {{ missingText(item) }}
          </span>
        </li>
      </ul>
      <template #footer>
        <div class="flex flex-wrap justify-end gap-2">
          <Button
            type="button"
            variant="outline"
            color="slate"
            :label="t('GUIDED_SETUP.PROFESSIONALS_STEP.UNLINKED_ADVANCE')"
            @click="advanceAnyway"
          />
          <Button
            type="button"
            :label="t('GUIDED_SETUP.PROFESSIONALS_STEP.UNLINKED_LINK')"
            @click="linkNow"
          />
        </div>
      </template>
    </Dialog>
  </div>
</template>
