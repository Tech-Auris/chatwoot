<script setup>
import { computed, nextTick, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRoute } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useAdmin } from 'dashboard/composables/useAdmin';
import ClinicUnitsAPI from 'dashboard/api/clinicUnits';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import TabBar from 'dashboard/components-next/tabbar/TabBar.vue';
import ErpLinkSummary from 'dashboard/components-next/clinic/ErpLinkSummary.vue';
import CompletenessCard from './components/CompletenessCard.vue';
import InfoTab from './components/InfoTab.vue';
import HoursTab from './components/HoursTab.vue';
import ScopeTab from './components/ScopeTab.vue';
import PoliciesTab from './components/PoliciesTab.vue';
import AssistantTab from './components/AssistantTab.vue';
import InsuranceTab from './components/InsuranceTab.vue';
import ProceduresTab from './components/ProceduresTab.vue';
import ProfessionalsTab from './components/ProfessionalsTab.vue';
import ClinicalTemplatesTab from './components/ClinicalTemplatesTab.vue';
import { toForm, toPayload } from './helpers';

const { t } = useI18n();
const route = useRoute();
const { isAdmin, isManager } = useAdmin();

const TABS = [
  { key: 'INFO', component: InfoTab },
  { key: 'HOURS', component: HoursTab },
  { key: 'SCOPE', component: ScopeTab },
  { key: 'POLICIES', component: PoliciesTab },
  // Saved section by section, apart from the unit form.
  { key: 'INSURANCE', component: InsuranceTab, standalone: true },
  { key: 'PROCEDURES', component: ProceduresTab, standalone: true },
  { key: 'PROFESSIONALS', component: ProfessionalsTab, standalone: true },
  // Account-wide: they don't edit the unit form (the assistant only takes its name).
  { key: 'ASSISTANT', component: AssistantTab, standalone: true },
  {
    key: 'RECORD_TEMPLATES',
    component: ClinicalTemplatesTab,
    standalone: true,
  },
];

const units = ref([]);
const unit = ref(null);
const form = ref(null);
const activeTab = ref(0);
const tabBar = ref(null);
const isLoading = ref(true);
const isSaving = ref(false);
const unlinkedOnly = ref(false);

const show = payload => {
  unit.value = payload;
  form.value = toForm(payload);
};

const openUnit = async id => {
  const { data } = await ClinicUnitsAPI.show(id);
  show(data.payload);
};

// After a tab saves something the unit shows (completeness, scope), without touching the form.
const refreshUnit = async payload => {
  if (payload) {
    unit.value = payload;
    return;
  }
  const { data } = await ClinicUnitsAPI.show(unit.value.id);
  unit.value = data.payload;
};

const canEdit = computed(() => isAdmin.value || isManager.value);
const tabs = computed(() =>
  TABS.map(tab => ({ label: t(`CLINIC_SETTINGS.TABS.${tab.key}`) }))
);
const unitOptions = computed(() =>
  units.value
    .filter(
      item =>
        !unlinkedOnly.value ||
        !item.integration_code ||
        item.id === unit.value?.id
    )
    .map(item => ({ value: item.id, label: item.name }))
);
const selectedUnitId = computed({
  get: () => unit.value?.id ?? '',
  set: id => openUnit(id),
});

// The tabs scroll sideways on a narrow page: bring the picked one into view.
const selectTab = async tab => {
  activeTab.value = tabs.value.indexOf(tab);
  await nextTick();
  tabBar.value
    ?.querySelectorAll('button')
    [activeTab.value]?.scrollIntoView({ block: 'nearest', inline: 'nearest' });
};

const loadUnits = async () => {
  const { data } = await ClinicUnitsAPI.get();
  units.value = data.payload;
};

const newUnit = () => {
  unit.value = null;
  form.value = toForm({ name: t('CLINIC_SETTINGS.NEW_UNIT_NAME') });
  activeTab.value = 0;
};

const save = async () => {
  isSaving.value = true;
  try {
    const payload = toPayload(form.value);
    const { data } = unit.value
      ? await ClinicUnitsAPI.update(unit.value.id, payload)
      : await ClinicUnitsAPI.create(payload);
    show(data.payload);
    await loadUnits();
    useAlert(t('CLINIC_SETTINGS.SAVED'));
  } catch (error) {
    useAlert(error.response?.data?.message || t('CLINIC_SETTINGS.SAVE_ERROR'));
  } finally {
    isSaving.value = false;
  }
};

// `?tab=HOURS&unit=3` (from the clinic overview) opens that tab of that unit.
onMounted(async () => {
  await loadUnits();
  activeTab.value = Math.max(
    0,
    TABS.findIndex(tab => tab.key === route.query.tab)
  );
  const requested = units.value.find(
    item => item.id === Number(route.query.unit)
  );
  if (units.value.length) await openUnit((requested || units.value[0]).id);
  else if (canEdit.value) newUnit();
  isLoading.value = false;
});
</script>

<template>
  <SettingsLayout
    :is-loading="isLoading"
    :loading-message="t('CLINIC_SETTINGS.LOADING')"
  >
    <template #header>
      <BaseSettingsHeader
        :title="t('CLINIC_SETTINGS.HEADER.TITLE')"
        :description="t('CLINIC_SETTINGS.HEADER.DESCRIPTION')"
      >
        <template v-if="canEdit" #actions>
          <Button
            :label="t('CLINIC_SETTINGS.NEW_UNIT')"
            variant="outline"
            size="sm"
            @click="newUnit"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #body>
      <p v-if="!form" class="text-sm text-n-slate-11">
        {{ t('CLINIC_SETTINGS.EMPTY') }}
      </p>
      <div v-else class="flex flex-col gap-5 pt-4 border-t border-n-weak">
        <div class="flex flex-wrap items-center justify-between gap-3">
          <Select
            v-if="units.length > 1"
            v-model="selectedUnitId"
            :options="unitOptions"
          />
          <span v-else class="text-base font-semibold text-n-slate-12">
            {{ form.name }}
          </span>
          <Button
            v-if="canEdit && !TABS[activeTab].standalone"
            :label="t('CLINIC_SETTINGS.SAVE')"
            :is-loading="isSaving"
            size="sm"
            @click="save"
          />
        </div>
        <ErpLinkSummary
          v-if="units.length"
          v-model="unlinkedOnly"
          :groups="[{ records: units }]"
        />
        <p v-if="!canEdit" class="text-xs text-n-slate-11">
          {{ t('CLINIC_SETTINGS.READ_ONLY') }}
        </p>
        <CompletenessCard v-if="unit" :completeness="unit.completeness" />
        <div
          ref="tabBar"
          class="max-w-full overflow-x-auto [scrollbar-width:none] [&::-webkit-scrollbar]:hidden"
        >
          <TabBar
            class="!w-max"
            :tabs="tabs"
            :initial-active-tab="activeTab"
            @tab-changed="selectTab"
          />
        </div>
        <AssistantTab
          v-if="TABS[activeTab].key === 'ASSISTANT'"
          :disabled="!canEdit"
        />
        <ClinicalTemplatesTab
          v-else-if="TABS[activeTab].key === 'RECORD_TEMPLATES'"
          :disabled="!canEdit"
        />
        <template v-else-if="TABS[activeTab].standalone">
          <component
            :is="TABS[activeTab].component"
            v-if="unit"
            :unit="unit"
            :disabled="!canEdit"
            @updated="payload => refreshUnit(payload)"
          />
          <p v-else class="text-sm text-n-slate-11">
            {{ t('CLINIC_SETTINGS.INSURANCE.SAVE_UNIT_FIRST') }}
          </p>
        </template>
        <component
          :is="TABS[activeTab].component"
          v-else
          :key="unit?.id"
          v-model="form"
          :disabled="!canEdit"
        />
      </div>
    </template>
  </SettingsLayout>
</template>
