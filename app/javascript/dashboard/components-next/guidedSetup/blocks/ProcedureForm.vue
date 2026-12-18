<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import FieldHelpLabel from 'dashboard/components-next/fieldHelp/FieldHelpLabel.vue';
import { FIELD_HELP_KEYS } from 'dashboard/components-next/fieldHelp/fieldHelpKeys';
import CurrencyInput from '../inputs/CurrencyInput.vue';
import LinkChips from '../parts/LinkChips.vue';
import UnitsPicker from '../parts/UnitsPicker.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import {
  CATEGORY_NAME_MAX,
  PROCEDURE_NAME_MAX,
  PROCEDURE_NOTE_MAX,
  customCategories,
  formatCents,
  planOptions,
} from '../catalog';

// The procedure modal: name and category, note, duration, units, the two switches, the price in
// each table (private required; a table without its own price follows it) and, without a
// specific professional, the insurer plans taken.
const draft = defineModel({ type: Object, required: true });
const { t } = useI18n();
const { state, unitOptions } = useGuidedSetup();

const NEW_CATEGORY = '__new__';
const isMultiUnit = computed(() => unitOptions.value.length > 1);

const categoryGroups = computed(() => {
  const own = customCategories(
    state.catalog.procedures.filter(item => item.key !== draft.value.key)
  );
  return [
    ...(own.length
      ? [
          {
            label: t('GUIDED_SETUP.PROCEDURES_STEP.GROUP_CLINIC'),
            options: own.map(name => ({ value: `custom:${name}`, label: name })),
          },
        ]
      : []),
    {
      label: t('GUIDED_SETUP.PROCEDURES_STEP.GROUP_CATALOG'),
      options: [
        ...state.catalog.kinds.map(kind => ({
          value: `kind:${kind.id}`,
          label: kind.name,
        })),
        {
          value: NEW_CATEGORY,
          label: t('GUIDED_SETUP.PROCEDURES_STEP.NEW_CATEGORY'),
        },
      ],
    },
  ];
});

const category = computed({
  get: () => {
    const { category: current, isNewCategory } = draft.value;
    if (isNewCategory) return NEW_CATEGORY;
    if (current.kind_id) return `kind:${current.kind_id}`;
    return current.name ? `custom:${current.name}` : '';
  },
  set: value => {
    if (value === NEW_CATEGORY) {
      draft.value.isNewCategory = true;
      draft.value.category = { kind_id: null, name: '' };
    } else if (value.startsWith('kind:')) {
      const id = Number(value.slice(5));
      const kind = state.catalog.kinds.find(item => item.id === id);
      draft.value.isNewCategory = false;
      draft.value.category = { kind_id: id, name: kind?.name || '' };
    } else {
      draft.value.isNewCategory = false;
      draft.value.category = { kind_id: null, name: value.slice(7) };
    }
  },
});

const duration = computed({
  get: () => draft.value.duration_minutes ?? '',
  set: value => {
    const minutes = parseInt(value, 10);
    draft.value.duration_minutes = minutes > 0 ? minutes : null;
  },
});

// Every table of the procedure's units, even the ones turned off in it (the "Ativa" row).
const tables = computed(() =>
  state.catalog.tables.filter(table =>
    table.unit_ids.some(id => draft.value.unit_ids.includes(id))
  )
);
const rule = key =>
  draft.value.table_prices[key] || {
    amount_cents: 0,
    on_request: false,
    inactive: false,
  };
const setRule = (key, patch) => {
  const next = { ...rule(key), ...patch };
  const prices = { ...draft.value.table_prices };
  if (!next.inactive && !next.on_request && !(next.amount_cents > 0))
    delete prices[key];
  else prices[key] = next;
  draft.value.table_prices = prices;
};
const tablePlaceholder = key => {
  const current = rule(key);
  if (current.inactive) return t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_INACTIVE');
  if (current.on_request || draft.value.on_request)
    return t('GUIDED_SETUP.PRICE.ON_REQUEST');
  return draft.value.price_cents > 0
    ? formatCents(draft.value.price_cents)
    : formatCents(0);
};

const coverageOptions = computed(() =>
  planOptions(state.catalog.insurers, t, { unitIds: draft.value.unit_ids })
);
</script>

<template>
  <div class="flex flex-col gap-5">
    <div class="grid gap-4 sm:grid-cols-2">
      <Input
        v-model="draft.name"
        autofocus
        :maxlength="PROCEDURE_NAME_MAX"
        :label="`${t('GUIDED_SETUP.PROCEDURES_STEP.NAME')} *`"
        :placeholder="t('GUIDED_SETUP.PROCEDURES_STEP.NAME_PLACEHOLDER')"
      />
      <div class="flex flex-col gap-1">
        <FieldHelpLabel
          :label="`${t('GUIDED_SETUP.PROCEDURES_STEP.CATEGORY')} *`"
          :help-key="FIELD_HELP_KEYS.SETUP.CATEGORY"
        />
        <Select
          v-model="category"
          class="w-full [&_select]:w-full"
          :groups="categoryGroups"
          :placeholder="t('GUIDED_SETUP.PROCEDURES_STEP.CATEGORY_PLACEHOLDER')"
        />
        <Input
          v-if="draft.isNewCategory"
          v-model="draft.category.name"
          autofocus
          :maxlength="CATEGORY_NAME_MAX"
          :aria-label="t('GUIDED_SETUP.PROCEDURES_STEP.NEW_CATEGORY_NAME')"
          :placeholder="t('GUIDED_SETUP.PROCEDURES_STEP.NEW_CATEGORY_NAME')"
        />
      </div>
    </div>

    <div class="grid gap-4 sm:grid-cols-[1fr_12rem]">
      <div class="flex flex-col gap-1">
        <FieldHelpLabel
          for="guided-setup-procedure-note"
          :label="t('GUIDED_SETUP.PROCEDURES_STEP.NOTE_LABEL')"
          :help-key="FIELD_HELP_KEYS.SETUP.PROCEDURE_NOTE"
        />
        <Input
          id="guided-setup-procedure-note"
          v-model="draft.notes"
          :maxlength="PROCEDURE_NOTE_MAX"
          :placeholder="t('GUIDED_SETUP.PROCEDURES_STEP.NOTE_PLACEHOLDER')"
        />
      </div>
      <div class="flex flex-col gap-1">
        <FieldHelpLabel
          for="guided-setup-procedure-duration"
          :label="`${t('GUIDED_SETUP.PROCEDURES_STEP.DURATION')} *`"
          :help-key="FIELD_HELP_KEYS.PROCEDURE.DURATION"
        />
        <div class="flex items-center gap-2">
          <Input
            id="guided-setup-procedure-duration"
            v-model="duration"
            type="number"
            min="1"
            inputmode="numeric"
            :placeholder="t('GUIDED_SETUP.PROCEDURES_STEP.DURATION_PLACEHOLDER')"
          />
          <span class="text-xs text-n-slate-11 shrink-0">
            {{ t('GUIDED_SETUP.PROCEDURES_STEP.DURATION_UNIT') }}
          </span>
        </div>
      </div>
    </div>

    <UnitsPicker
      v-if="isMultiUnit"
      v-model="draft.unit_ids"
      :units="unitOptions"
      :label="t('GUIDED_SETUP.PROCEDURES_STEP.UNITS')"
    />

    <div class="grid gap-2 sm:grid-cols-2">
      <div
        class="flex items-center gap-2 px-3 py-2.5 border rounded-control border-n-weak"
      >
        <Switch
          id="guided-setup-procedure-bookable"
          :model-value="draft.ai_bookable && !draft.on_request"
          :disabled="draft.on_request"
          @update:model-value="draft.ai_bookable = $event"
        />
        <FieldHelpLabel
          for="guided-setup-procedure-bookable"
          :label="t('GUIDED_SETUP.PROCEDURES_STEP.AI_BOOKABLE')"
          :help-key="FIELD_HELP_KEYS.SETUP.AI_BOOKABLE"
        />
      </div>
      <div
        class="flex items-center gap-2 px-3 py-2.5 border rounded-control border-n-weak"
      >
        <Switch
          id="guided-setup-procedure-professional"
          v-model="draft.requires_professional"
        />
        <FieldHelpLabel
          for="guided-setup-procedure-professional"
          :label="t('GUIDED_SETUP.PROCEDURES_STEP.REQUIRES_PROFESSIONAL')"
          :help-key="FIELD_HELP_KEYS.SETUP.REQUIRES_PROFESSIONAL"
        />
      </div>
    </div>

    <div class="flex flex-col gap-2">
      <FieldHelpLabel
        :label="`${t('GUIDED_SETUP.PROCEDURES_STEP.PRICE')} *`"
        :help-key="FIELD_HELP_KEYS.SETUP.PRICE"
      />
      <div class="overflow-x-auto border rounded-control border-n-weak">
        <table class="w-full text-sm">
          <thead class="text-xs bg-n-alpha-1 text-n-slate-11">
            <tr>
              <th class="w-28 px-3 py-2 font-medium text-left">
                <span class="sr-only">
                  {{ t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_RULE') }}
                </span>
              </th>
              <th class="px-3 py-2 font-medium text-left text-n-slate-12">
                {{ t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_PRIVATE') }}
              </th>
              <th
                v-for="table in tables"
                :key="table.key"
                class="px-3 py-2 font-medium text-left text-n-slate-12"
              >
                {{ table.name }}
              </th>
            </tr>
          </thead>
          <tbody class="divide-y divide-n-weak">
            <tr>
              <th
                scope="row"
                class="px-3 py-2 text-xs font-normal text-left text-n-slate-11"
              >
                {{ t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_VALUE') }}
              </th>
              <td class="px-3 py-2 min-w-36">
                <CurrencyInput
                  v-model="draft.price_cents"
                  :aria-label="t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_PRIVATE')"
                  :disabled="draft.on_request"
                  :placeholder="
                    draft.on_request
                      ? t('GUIDED_SETUP.PRICE.ON_REQUEST')
                      : formatCents(0)
                  "
                />
              </td>
              <td
                v-for="table in tables"
                :key="table.key"
                class="px-3 py-2 align-top min-w-36"
              >
                <CurrencyInput
                  :model-value="
                    rule(table.key).on_request || rule(table.key).inactive
                      ? 0
                      : rule(table.key).amount_cents
                  "
                  :aria-label="table.name"
                  :disabled="rule(table.key).on_request || rule(table.key).inactive"
                  :placeholder="tablePlaceholder(table.key)"
                  @update:model-value="
                    setRule(table.key, { amount_cents: $event })
                  "
                />
                <p
                  v-if="
                    !(rule(table.key).amount_cents > 0) &&
                    !rule(table.key).on_request &&
                    !rule(table.key).inactive
                  "
                  class="mt-1 mb-0 text-2xs text-n-slate-11"
                >
                  {{ t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_SAME') }}
                </p>
              </td>
            </tr>
            <tr>
              <th
                scope="row"
                class="px-3 py-2 text-xs font-normal text-left text-n-slate-11"
              >
                {{ t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_ON_REQUEST') }}
              </th>
              <td class="px-3 py-2">
                <Switch v-model="draft.on_request" />
              </td>
              <td v-for="table in tables" :key="table.key" class="px-3 py-2">
                <Switch
                  :model-value="rule(table.key).on_request"
                  :disabled="rule(table.key).inactive"
                  @update:model-value="
                    setRule(table.key, { on_request: $event })
                  "
                />
              </td>
            </tr>
            <tr v-if="tables.length">
              <th
                scope="row"
                class="px-3 py-2 text-xs font-normal text-left text-n-slate-11"
              >
                {{ t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_ACTIVE') }}
              </th>
              <td class="px-3 py-2 text-xs text-n-slate-11">
                {{ t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_ALWAYS') }}
              </td>
              <td v-for="table in tables" :key="table.key" class="px-3 py-2">
                <Switch
                  :model-value="!rule(table.key).inactive"
                  @update:model-value="
                    setRule(table.key, { inactive: !$event })
                  "
                />
              </td>
            </tr>
          </tbody>
        </table>
      </div>
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('GUIDED_SETUP.PROCEDURES_STEP.PRICE_NOTE') }}
      </p>
    </div>

    <div class="flex flex-col gap-2">
      <FieldHelpLabel
        :label="t('GUIDED_SETUP.PROCEDURES_STEP.INSURERS')"
        :help-key="FIELD_HELP_KEYS.SETUP.PROCEDURE_INSURERS"
      />
      <p v-if="draft.requires_professional" class="mb-0 text-xs text-n-slate-11">
        {{ t('GUIDED_SETUP.PROCEDURES_STEP.INSURERS_BY_PROFESSIONAL') }}
      </p>
      <LinkChips
        v-else
        v-model="draft.coverages"
        :items="coverageOptions"
        :empty-text="t('GUIDED_SETUP.PROCEDURES_STEP.INSURERS_EMPTY')"
      />
    </div>
  </div>
</template>
