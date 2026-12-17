<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import { FIELD_HELP_KEYS } from 'dashboard/components-next/fieldHelp/fieldHelpKeys';
import GuidedSetupCard from '../GuidedSetupCard.vue';
import LinkChips from '../parts/LinkChips.vue';
import SpecialtyPicker from '../parts/SpecialtyPicker.vue';
import UnitsPicker from '../parts/UnitsPicker.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import {
  PROFESSIONAL_PREFIXES,
  categoryLabel,
  planOptions,
  prefixLabel,
  procedurePriceLabel,
  proceduresOfUnits,
  professionalDisplayName,
  tablePriceLabel,
  tablesOfProcedure,
} from '../catalog';

// One professional, by section: `data` (prefix, name, specialties, units: the only required
// part), `insurers` (the insurers they take) or `procedures` (what they perform and, per
// procedure, the extra price tables and insurer plans taken). The private price always applies.
const props = defineProps({
  section: { type: String, default: 'data' },
});
const draft = defineModel({ type: Object, required: true });
const { t } = useI18n();
const { state, unitOptions } = useGuidedSetup();
const PRIVATE = '__private__';

const catalog = computed(() => state.catalog);
const prefixOptions = PROFESSIONAL_PREFIXES.map(value => ({
  value,
  label: value
    ? prefixLabel(value, t)
    : t('GUIDED_SETUP.PROFESSIONALS_STEP.NO_PREFIX'),
}));
const displayName = computed(() => professionalDisplayName(draft.value, t));

const insurerItems = computed(() =>
  catalog.value.insurers.map(insurer => ({
    id: insurer.key,
    label: insurer.name,
  }))
);
const available = computed(() =>
  proceduresOfUnits(catalog.value.procedures, draft.value.unit_ids)
);
const plans = computed(() =>
  planOptions(catalog.value.insurers, t, {
    insurerKeys: draft.value.insurers,
  })
);

// Changing the units drops the procedures no longer in them; changing the insurers, the plans.
const units = computed({
  get: () => draft.value.unit_ids,
  set: ids => {
    draft.value.unit_ids = ids;
    const keys = proceduresOfUnits(catalog.value.procedures, ids).map(
      procedure => procedure.key
    );
    draft.value.procedures = draft.value.procedures.filter(link =>
      keys.includes(link.procedure)
    );
  },
});
const insurers = computed({
  get: () => draft.value.insurers,
  set: keys => {
    draft.value.insurers = keys;
    const valid = planOptions(catalog.value.insurers, t, {
      insurerKeys: keys,
    }).map(option => option.id);
    draft.value.procedures.forEach(link => {
      link.plans = link.plans.filter(id => valid.includes(id));
    });
  },
});
const linkedProcedures = computed({
  get: () => draft.value.procedures.map(link => link.procedure),
  set: keys => {
    draft.value.procedures = keys.map(
      key =>
        draft.value.procedures.find(link => link.procedure === key) || {
          procedure: key,
          tables_off: [],
          plans: [],
        }
    );
  },
});

const procedureOf = link =>
  catalog.value.procedures.find(procedure => procedure.key === link.procedure);
const privateChips = link => {
  const procedure = procedureOf(link);
  const unitIds = procedure.unit_ids.filter(id =>
    draft.value.unit_ids.includes(id)
  );
  return [
    {
      id: PRIVATE,
      label: t('GUIDED_SETUP.PROFESSIONALS_STEP.PRIVATE_CHIP', {
        price: procedurePriceLabel(procedure, t),
      }),
    },
    ...tablesOfProcedure(catalog.value.tables, procedure, unitIds).map(
      table => ({
        id: table.key,
        label: `${table.name} · ${tablePriceLabel(procedure, table.key, t)}`,
      })
    ),
  ];
};
// The chips show the tables taken; the draft keeps the ones turned off.
const takenTables = link =>
  privateChips(link)
    .map(chip => chip.id)
    .filter(id => id !== PRIVATE && !link.tables_off.includes(id));
const setTakenTables = (link, ids) => {
  link.tables_off = privateChips(link)
    .map(chip => chip.id)
    .filter(id => id !== PRIVATE && !ids.includes(id));
};

const createSpecialty = name => {
  state.catalog.specialties.push({ name, pending_review: true });
  useAlert(t('GUIDED_SETUP.PROFESSIONALS_STEP.SPECIALTY_ADDED'));
};
</script>

<template>
  <div class="flex flex-col gap-5">
    <GuidedSetupCard v-if="props.section === 'data'">
      <div class="grid gap-4 sm:grid-cols-[10rem_1fr]">
        <div class="flex flex-col gap-1">
          <label class="mb-0.5 text-heading-3 text-n-slate-12">
            {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.PREFIX') }}
          </label>
          <Select
            v-model="draft.prefix"
            class="w-full [&_select]:w-full"
            :options="prefixOptions"
          />
        </div>
        <Input
          v-model="draft.name"
          autofocus
          :label="`${t('GUIDED_SETUP.PROFESSIONALS_STEP.NAME')} *`"
          :placeholder="t('GUIDED_SETUP.PROFESSIONALS_STEP.NAME_PLACEHOLDER')"
        />
      </div>
      <p class="-mt-2 mb-0 text-xs text-n-slate-11">
        {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.PREVIEW') }}
        <strong class="text-n-slate-12">{{ displayName || '—' }}</strong>
      </p>
      <div class="flex flex-col gap-1">
        <FieldHelpLabel
          for="guided-setup-specialty"
          :label="`${t('GUIDED_SETUP.PROFESSIONALS_STEP.SPECIALTY')} *`"
          :help-key="FIELD_HELP_KEYS.SETUP.SPECIALTY"
        />
        <SpecialtyPicker
          id="guided-setup-specialty"
          v-model="draft.specialties"
          :options="catalog.specialties"
          @create="createSpecialty"
        />
      </div>
      <p v-if="unitOptions.length === 1" class="mb-0 text-xs text-n-slate-11">
        {{
          t('GUIDED_SETUP.PROFESSIONALS_STEP.ONLY_UNIT', {
            unit: unitOptions[0].name,
          })
        }}
      </p>
      <div v-else class="flex flex-col gap-1">
        <FieldHelpLabel
          :label="`${t('GUIDED_SETUP.PROFESSIONALS_STEP.UNITS')} *`"
          :help-key="FIELD_HELP_KEYS.SETUP.PROFESSIONAL_UNITS"
        />
        <UnitsPicker
          v-model="units"
          :units="unitOptions"
          label=""
          :error="
            draft.name.trim() && !draft.unit_ids.length
              ? t('GUIDED_SETUP.PROFESSIONALS_STEP.UNITS_ERROR')
              : ''
          "
        />
      </div>
    </GuidedSetupCard>

    <GuidedSetupCard
      v-else
      :title="
        props.section === 'insurers'
          ? t('GUIDED_SETUP.PROFESSIONALS_STEP.LINKS_TITLE_INSURERS')
          : t('GUIDED_SETUP.PROFESSIONALS_STEP.LINKS_TITLE_PROCEDURES')
      "
      :description="t('GUIDED_SETUP.PROFESSIONALS_STEP.LINKS_NOTE')"
    >
      <div v-if="props.section === 'insurers'" class="flex flex-col gap-2">
        <FieldHelpLabel
          :label="t('GUIDED_SETUP.PROFESSIONALS_STEP.INSURERS')"
          :help-key="FIELD_HELP_KEYS.SETUP.PROFESSIONAL_INSURERS"
        />
        <LinkChips
          v-model="insurers"
          :items="insurerItems"
          :empty-text="t('GUIDED_SETUP.PROFESSIONALS_STEP.INSURERS_EMPTY')"
        />
      </div>

      <template v-else>
        <div class="flex flex-col gap-2">
          <span class="text-heading-3 text-n-slate-12">
            {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.PROCEDURES') }}
          </span>
          <LinkChips
            v-model="linkedProcedures"
            :items="
              available.map(procedure => ({
                id: procedure.key,
                label: procedure.name,
              }))
            "
            :empty-text="
              draft.unit_ids.length
                ? t('GUIDED_SETUP.PROFESSIONALS_STEP.PROCEDURES_EMPTY')
                : t('GUIDED_SETUP.PROFESSIONALS_STEP.PROCEDURES_NO_UNITS')
            "
          />
        </div>
        <div v-if="draft.procedures.length" class="flex flex-col gap-2">
          <FieldHelpLabel
            :label="t('GUIDED_SETUP.PROFESSIONALS_STEP.PRICES')"
            :help-key="FIELD_HELP_KEYS.SETUP.PROFESSIONAL_PRICES"
          />
          <div class="overflow-x-auto border rounded-card border-n-weak">
            <table class="w-full text-sm">
              <thead class="text-xs bg-n-alpha-1 text-n-slate-11">
                <tr>
                  <th class="w-[24%] px-3 py-2 font-medium text-left">
                    {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.PRICES_PROCEDURE') }}
                  </th>
                  <th class="w-[38%] px-3 py-2 font-medium text-left">
                    {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.PRICES_PRIVATE') }}
                  </th>
                  <th class="px-3 py-2 font-medium text-left">
                    {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.PRICES_INSURERS') }}
                  </th>
                </tr>
              </thead>
              <tbody class="divide-y divide-n-weak">
                <tr v-for="link in draft.procedures" :key="link.procedure">
                  <td class="px-3 py-2 align-top">
                    <span class="block font-medium text-n-slate-12">
                      {{ procedureOf(link).name }}
                    </span>
                    <span class="block text-xs text-n-slate-11">
                      {{ categoryLabel(procedureOf(link), catalog.kinds) }}
                    </span>
                  </td>
                  <td class="px-3 py-2 align-top">
                    <LinkChips
                      :model-value="takenTables(link)"
                      :items="privateChips(link)"
                      :locked="[PRIVATE]"
                      @update:model-value="setTakenTables(link, $event)"
                    />
                  </td>
                  <td class="px-3 py-2 align-top">
                    <LinkChips
                      v-model="link.plans"
                      :items="plans"
                      :empty-text="
                        t('GUIDED_SETUP.PROFESSIONALS_STEP.PLANS_EMPTY')
                      "
                    />
                    <p
                      v-if="plans.length && !link.plans.length"
                      class="mt-1.5 mb-0 text-2xs text-n-slate-11"
                    >
                      {{ t('GUIDED_SETUP.PROFESSIONALS_STEP.PLANS_NONE') }}
                    </p>
                  </td>
                </tr>
              </tbody>
            </table>
          </div>
        </div>
      </template>
    </GuidedSetupCard>
  </div>
</template>
