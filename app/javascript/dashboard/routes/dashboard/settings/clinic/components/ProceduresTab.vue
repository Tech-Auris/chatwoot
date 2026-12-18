<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import ClinicUnitRecordsAPI from 'dashboard/api/clinicUnitRecords';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import ErpLinkSummary from 'dashboard/components-next/clinic/ErpLinkSummary.vue';
import ProcedureEditor from './ProcedureEditor.vue';
import { fromCents } from '../helpers';

// Procedimentos: the unit's categories and procedures, each saved on its own.
const props = defineProps({
  unit: { type: Object, required: true },
  disabled: { type: Boolean, default: false },
});

const emit = defineEmits(['updated']);
const { t } = useI18n();
const accountId = useMapGetter('getCurrentAccountId');
const accountGetter = useMapGetter('accounts/getAccount');

const categories = ref([]);
const kinds = ref([]);
const procedures = ref([]);
const editing = ref(null);
const newCategory = ref(null);
const categoryFilter = ref('');
const search = ref('');
const isSaving = ref(false);
const unlinkedOnly = ref(false);

// TUSS is for insurance billing, which only exists with the Prontuário Auris plan.
const showTuss = computed(
  () => accountGetter.value(accountId.value)?.erp_enabled === true
);
const kindOptions = computed(() =>
  kinds.value.map(kind => ({ value: kind.id, label: kind.name }))
);
const filterOptions = computed(() => [
  { value: '', label: t('CLINIC_SETTINGS.PROCEDURES.ALL_CATEGORIES') },
  ...categories.value.map(category => ({
    value: category.id,
    label: category.display_name,
  })),
]);
const visibleProcedures = computed(() =>
  procedures.value.filter(
    procedure =>
      (!categoryFilter.value ||
        procedure.clinic_procedure_category_id === categoryFilter.value) &&
      (!unlinkedOnly.value || !procedure.integration_code) &&
      procedure.name.toLowerCase().includes(search.value.toLowerCase())
  )
);
const withoutDuration = computed(
  () =>
    procedures.value.filter(
      procedure => procedure.active && !procedure.duration_minutes
    ).length
);

const categoryName = id =>
  categories.value.find(category => category.id === id)?.display_name || '—';
const priceLabel = procedure =>
  procedure.price_state === 'amount'
    ? `R$ ${fromCents(procedure.base_price_cents)}`
    : t(
        `CLINIC_SETTINGS.PROCEDURES.PRICE_STATE.${procedure.price_state.toUpperCase()}`
      );

const load = async () => {
  const [categoryResponse, procedureResponse] = await Promise.all([
    ClinicUnitRecordsAPI.list(props.unit.id, 'procedure_categories'),
    ClinicUnitRecordsAPI.list(props.unit.id, 'procedures'),
  ]);
  categories.value = categoryResponse.data.payload;
  kinds.value = categoryResponse.data.kinds;
  procedures.value = procedureResponse.data.payload;
};

const withSaving = async action => {
  isSaving.value = true;
  try {
    await action();
    await load();
    emit('updated');
    useAlert(t('CLINIC_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(error.response?.data?.message || t('CLINIC_SETTINGS.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};

const saveCategory = category =>
  withSaving(async () => {
    await ClinicUnitRecordsAPI.save(props.unit.id, 'procedure_categories', category);
    newCategory.value = null;
  });

const saveProcedure = procedure =>
  withSaving(async () => {
    await ClinicUnitRecordsAPI.save(props.unit.id, 'procedures', procedure);
    editing.value = null;
  });

const addCategory = () => {
  newCategory.value = {
    procedure_category_kind_id: kinds.value[0]?.id,
    name: '',
    description: '',
    requires_specific_professional: false,
    active: true,
  };
};

const addProcedure = () => {
  editing.value = {
    name: '',
    price_state: 'unset',
    ai_bookable: true,
    requires_specific_professional: false,
    active: true,
  };
};

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-6">
    <section class="flex flex-col gap-3">
      <h3 class="text-sm font-semibold text-n-slate-12">
        {{ t('CLINIC_SETTINGS.PROCEDURES.CATEGORIES') }}
      </h3>
      <div class="flex flex-wrap gap-2">
        <button
          v-for="category in categories"
          :key="category.id"
          type="button"
          class="px-2 py-1 text-xs rounded-md bg-n-slate-3 text-n-slate-12"
          :class="{ 'line-through text-n-slate-11': !category.active }"
          :disabled="disabled"
          @click="saveCategory({ ...category, active: !category.active })"
        >
          {{ category.display_name }}
        </button>
      </div>
      <div
        v-if="newCategory"
        class="grid items-end grid-cols-1 gap-2 md:grid-cols-[1fr_1fr_auto_auto]"
      >
        <Select
          v-model="newCategory.procedure_category_kind_id"
          class="!w-full [&>select]:w-full"
          :options="kindOptions"
        />
        <Input
          v-model="newCategory.name"
          :placeholder="t('CLINIC_SETTINGS.PROCEDURES.CATEGORY_NAME')"
        />
        <label class="flex items-center gap-2 text-sm text-n-slate-12">
          <Switch v-model="newCategory.requires_specific_professional" />
          {{ t('CLINIC_SETTINGS.PROCEDURES.REQUIRES_SPECIFIC_PROFESSIONAL') }}
        </label>
        <Button
          :label="t('CLINIC_SETTINGS.SAVE')"
          :is-loading="isSaving"
          size="sm"
          @click="saveCategory(newCategory)"
        />
      </div>
      <Button
        v-else-if="!disabled"
        class="self-start"
        :label="t('CLINIC_SETTINGS.PROCEDURES.ADD_CATEGORY')"
        icon="i-lucide-plus"
        variant="link"
        size="sm"
        @click="addCategory"
      />
    </section>

    <section class="flex flex-col gap-3">
      <div class="flex flex-wrap items-center justify-between gap-3">
        <h3 class="text-sm font-semibold text-n-slate-12">
          {{ t('CLINIC_SETTINGS.PROCEDURES.TITLE') }}
        </h3>
        <div class="flex items-center gap-2">
          <Input
            v-model="search"
            :placeholder="t('CLINIC_SETTINGS.PROCEDURES.SEARCH')"
          />
          <Select v-model="categoryFilter" :options="filterOptions" />
        </div>
      </div>
      <ErpLinkSummary v-model="unlinkedOnly" :groups="[{ records: procedures }]" />
      <p v-if="withoutDuration" class="text-xs text-n-ruby-11">
        {{
          t('CLINIC_SETTINGS.PROCEDURES.WITHOUT_DURATION', {
            n: withoutDuration,
          })
        }}
      </p>
      <ProcedureEditor
        v-if="editing && !editing.id"
        :procedure="editing"
        :categories="categories"
        :show-tuss="showTuss"
        :is-saving="isSaving"
        @save="saveProcedure"
        @cancel="editing = null"
      />
      <Button
        v-else-if="!disabled && !editing"
        class="self-start"
        :label="t('CLINIC_SETTINGS.PROCEDURES.ADD_PROCEDURE')"
        icon="i-lucide-plus"
        variant="link"
        size="sm"
        @click="addProcedure"
      />
      <template v-for="procedure in visibleProcedures" :key="procedure.id">
        <ProcedureEditor
          v-if="editing && editing.id === procedure.id"
          :procedure="procedure"
          :categories="categories"
          :show-tuss="showTuss"
          :disabled="disabled"
          :is-saving="isSaving"
          @save="saveProcedure"
          @cancel="editing = null"
        />
        <button
          v-else
          type="button"
          class="grid items-center grid-cols-[1fr_auto_auto_auto] gap-4 px-3 py-2 text-left rounded-lg outline outline-1 outline-n-weak hover:bg-n-alpha-1"
          @click="editing = procedure"
        >
          <span
            class="text-sm text-n-slate-12"
            :class="{ 'line-through': !procedure.active }"
          >
            {{ procedure.name }}
          </span>
          <span class="text-xs text-n-slate-11">
            {{ categoryName(procedure.clinic_procedure_category_id) }}
          </span>
          <span
            class="text-xs"
            :class="
              procedure.duration_minutes ? 'text-n-slate-11' : 'text-n-ruby-11'
            "
          >
            {{
              procedure.duration_minutes
                ? t('CLINIC_SETTINGS.POLICIES.MINUTES', {
                    n: procedure.duration_minutes,
                  })
                : t('CLINIC_SETTINGS.PROCEDURES.NO_DURATION_SHORT')
            }}
          </span>
          <span class="text-xs text-n-slate-11">
            {{ priceLabel(procedure) }}
          </span>
        </button>
      </template>
    </section>
  </div>
</template>
