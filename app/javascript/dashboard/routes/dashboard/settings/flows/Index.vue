<script setup>
import { computed, onMounted, ref } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Banner from 'dashboard/components-next/banner/Banner.vue';
import { BaseTable } from 'dashboard/components-next/table';
import FlowRow from './components/FlowRow.vue';
import NewFlowDialog from './NewFlowDialog.vue';
import {
  downloadJsonFile,
  filterFlows,
  sortFlows,
  totalExecutions,
} from './helpers';

const STATUSES = ['draft', 'active', 'paused', 'testing'];

const { t, te } = useI18n();
const store = useStore();
const route = useRoute();
const router = useRouter();

const flows = useMapGetter('flows/getFlows');
const uiFlags = useMapGetter('flows/getUIFlags');
const inboxes = useMapGetter('inboxes/getInboxes');
const automationsToMigrate = useMapGetter('flows/getAutomationsToMigrate');

const searchQuery = ref('');
const statusFilter = ref('');
const sortBy = ref('updated');

const newFlowDialogRef = ref(null);
const fileInputRef = ref(null);
const confirmDialogRef = ref(null);
const importDialogRef = ref(null);
const migrateDialogRef = ref(null);
const migrationReportRef = ref(null);

const confirmation = ref({ title: '', description: '', confirmLabel: '' });
const isConfirming = ref(false);
let pendingConfirmation = null;

const importResult = ref({ flow: null, unresolved: [] });
const migrationReport = ref({ migrated: [], skipped: [] });

const statusOptions = computed(() => [
  { value: '', label: t('FLOWS.FILTERS.ALL_STATUSES') },
  ...STATUSES.map(status => ({
    value: status,
    label: t(`FLOWS.STATUS.${status.toUpperCase()}`),
  })),
]);

const sortOptions = computed(() => [
  { value: 'updated', label: t('FLOWS.FILTERS.SORT_UPDATED') },
  { value: 'name', label: t('FLOWS.FILTERS.SORT_NAME') },
]);

const visibleFlows = computed(() =>
  sortFlows(
    filterFlows(flows.value, {
      query: searchQuery.value,
      status: statusFilter.value,
    }),
    sortBy.value
  )
);

const tableHeaders = computed(() => [
  t('FLOWS.TABLE_HEADER.NAME'),
  t('FLOWS.TABLE_HEADER.TRIGGER'),
  t('FLOWS.TABLE_HEADER.INBOXES'),
  t('FLOWS.TABLE_HEADER.BLOCKS'),
  t('FLOWS.TABLE_HEADER.IN_PROGRESS'),
  t('FLOWS.TABLE_HEADER.STATUS'),
  t('FLOWS.TABLE_HEADER.UPDATED'),
  t('FLOWS.TABLE_HEADER.ACTIONS'),
]);

const errorMessage = error =>
  error?.response?.data?.error || t('FLOWS.API.ERROR');

const askConfirmation = ({ title, description, confirmLabel, onConfirm }) => {
  confirmation.value = { title, description, confirmLabel };
  pendingConfirmation = onConfirm;
  confirmDialogRef.value?.open();
};

const onConfirm = async () => {
  isConfirming.value = true;
  try {
    await pendingConfirmation();
    confirmDialogRef.value?.close();
  } catch (error) {
    useAlert(errorMessage(error));
  } finally {
    isConfirming.value = false;
  }
};

const openEditor = flow => {
  router.push({
    name: 'flows_edit',
    params: { accountId: route.params.accountId, flowId: flow.id },
  });
};

const changeStatus = async (flow, status) => {
  try {
    await store.dispatch('flows/update', { id: flow.id, status });
    useAlert(t(`FLOWS.STATUS_CHANGE.${status.toUpperCase()}`));
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const onToggle = flow =>
  changeStatus(flow, flow.status === 'paused' ? 'active' : 'paused');

// "Trazer automações": every standalone rule becomes a flow; the report lists what stayed behind.
const migrateAutomations = async () => {
  try {
    migrationReport.value = await store.dispatch('flows/migrateAutomations');
    migrateDialogRef.value?.close();
    migrationReportRef.value?.open();
    // The Automações menu retires once no standalone rule is left.
    store.dispatch('accounts/get', { silent: true });
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const duplicateFlow = async flow => {
  try {
    await store.dispatch('flows/duplicate', flow.id);
    useAlert(t('FLOWS.DUPLICATE.SUCCESS'));
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const exportFlow = async flow => {
  try {
    const exported = await store.dispatch('flows/export', flow.id);
    downloadJsonFile(`${flow.name}.json`, exported);
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const deleteFlow = flow => {
  const count = totalExecutions(flow);
  askConfirmation({
    title: t('FLOWS.DELETE.TITLE', { name: flow.name }),
    description: count
      ? t('FLOWS.DELETE.WITH_EXECUTIONS', { count }, count)
      : t('FLOWS.DELETE.DESCRIPTION'),
    confirmLabel: t('FLOWS.DELETE.CONFIRM'),
    onConfirm: async () => {
      await store.dispatch('flows/delete', flow.id);
      useAlert(t('FLOWS.DELETE.SUCCESS'));
    },
  });
};

const stopExecutions = flow => {
  const count = totalExecutions(flow);
  askConfirmation({
    title: t('FLOWS.STOP.TITLE'),
    description: t('FLOWS.STOP.DESCRIPTION', { count }, count),
    confirmLabel: t('FLOWS.STOP.CONFIRM'),
    onConfirm: async () => {
      const stopped = await store.dispatch('flows/stopExecutions', flow.id);
      useAlert(t('FLOWS.STOP.SUCCESS', { count: stopped }, stopped));
    },
  });
};

const ROW_ACTIONS = {
  duplicate: duplicateFlow,
  export: exportFlow,
  test: flow => changeStatus(flow, 'testing'),
  activate: flow => changeStatus(flow, 'active'),
  stop: stopExecutions,
  delete: deleteFlow,
};

const onRowAction = ({ action, flow }) => ROW_ACTIONS[action]?.(flow);

const kindLabel = kind => {
  const key = `FLOWS.IMPORT.KINDS.${kind}`;
  return te(key) ? t(key) : kind;
};

const onImportFile = async event => {
  const [file] = event.target.files;
  event.target.value = '';
  if (!file) return;

  let exportedFlow;
  try {
    exportedFlow = JSON.parse(await file.text());
  } catch {
    useAlert(t('FLOWS.IMPORT.INVALID_FILE'));
    return;
  }

  try {
    const result = await store.dispatch('flows/import', exportedFlow);
    if (result.unresolved.length) {
      importResult.value = result;
      importDialogRef.value?.open();
    } else {
      useAlert(t('FLOWS.IMPORT.SUCCESS'));
    }
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const openImportedFlow = () => {
  importDialogRef.value?.close();
  openEditor(importResult.value.flow);
};

onMounted(() => {
  store.dispatch('flows/get');
  store.dispatch('inboxes/get');
});
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching && !flows.length"
    :loading-message="$t('FLOWS.LOADING')"
    :no-records-found="!flows.length"
    :no-records-message="$t('FLOWS.EMPTY')"
  >
    <template #header>
      <BaseSettingsHeader
        v-model:search-query="searchQuery"
        :title="$t('FLOWS.HEADER')"
        :description="$t('FLOWS.DESCRIPTION')"
        :search-placeholder="$t('FLOWS.SEARCH_PLACEHOLDER')"
      >
        <template #filters>
          <Select v-model="statusFilter" :options="statusOptions" />
          <Select v-model="sortBy" :options="sortOptions" />
        </template>
        <template v-if="visibleFlows.length" #count>
          <span class="text-body-main text-n-slate-11 whitespace-nowrap">
            {{
              $t('FLOWS.COUNT', { n: visibleFlows.length }, visibleFlows.length)
            }}
          </span>
        </template>
        <template #actions>
          <input
            ref="fileInputRef"
            type="file"
            accept="application/json,.json"
            class="hidden"
            @change="onImportFile"
          />
          <Button
            :label="$t('FLOWS.ACTIONS.IMPORT')"
            icon="i-lucide-file-up"
            size="sm"
            slate
            faded
            :is-loading="uiFlags.isImporting"
            @click="fileInputRef?.click()"
          />
          <Button
            :label="$t('FLOWS.ACTIONS.NEW')"
            icon="i-lucide-plus"
            size="sm"
            @click="newFlowDialogRef?.open()"
          />
        </template>
      </BaseSettingsHeader>
    </template>
    <template #preBody>
      <Banner
        v-if="automationsToMigrate > 0"
        color="blue"
        class="mb-4"
        data-test="migrate-automations-banner"
        :action-label="$t('FLOWS.MIGRATE.BUTTON')"
        @action="migrateDialogRef?.open()"
      >
        {{
          $t(
            'FLOWS.MIGRATE.BANNER',
            { count: automationsToMigrate },
            automationsToMigrate
          )
        }}
      </Banner>
    </template>
    <template #body>
      <BaseTable
        :headers="tableHeaders"
        :items="visibleFlows"
        :no-data-message="$t('FLOWS.NO_RESULTS')"
      >
        <template #row="{ items }">
          <FlowRow
            v-for="flow in items"
            :key="flow.id"
            :flow="flow"
            :inboxes="inboxes"
            @edit="openEditor"
            @toggle="onToggle"
            @action="onRowAction"
          />
        </template>
      </BaseTable>
    </template>

    <NewFlowDialog ref="newFlowDialogRef" @created="openEditor" />

    <Dialog
      ref="confirmDialogRef"
      type="alert"
      :title="confirmation.title"
      :description="confirmation.description"
      :confirm-button-label="confirmation.confirmLabel"
      :is-loading="isConfirming"
      @confirm="onConfirm"
    />

    <Dialog
      ref="migrateDialogRef"
      :title="$t('FLOWS.MIGRATE.CONFIRM_TITLE')"
      :description="
        $t(
          'FLOWS.MIGRATE.CONFIRM_DESCRIPTION',
          { count: automationsToMigrate },
          automationsToMigrate
        )
      "
      :confirm-button-label="$t('FLOWS.MIGRATE.CONFIRM')"
      :is-loading="uiFlags.isMigrating"
      @confirm="migrateAutomations"
    />

    <Dialog
      ref="migrationReportRef"
      :title="$t('FLOWS.MIGRATE.REPORT_TITLE')"
      :show-cancel-button="false"
      :confirm-button-label="$t('FLOWS.MIGRATE.CLOSE')"
      @confirm="migrationReportRef?.close()"
    >
      <div class="flex flex-col gap-4" data-test="migration-report">
        <section
          v-if="migrationReport.migrated.length"
          class="flex flex-col gap-1"
        >
          <h4 class="mb-0 text-sm font-medium text-n-slate-12">
            {{
              $t(
                'FLOWS.MIGRATE.MIGRATED',
                { count: migrationReport.migrated.length },
                migrationReport.migrated.length
              )
            }}
          </h4>
          <ul class="flex flex-col gap-1 mb-0 list-none ltr:ml-0 rtl:mr-0">
            <li
              v-for="item in migrationReport.migrated"
              :key="item.rule_id"
              class="text-sm text-n-slate-11"
            >
              {{ item.name }}
            </li>
          </ul>
        </section>
        <section
          v-if="migrationReport.skipped.length"
          class="flex flex-col gap-1"
        >
          <h4 class="mb-0 text-sm font-medium text-n-ruby-11">
            {{
              $t(
                'FLOWS.MIGRATE.SKIPPED',
                { count: migrationReport.skipped.length },
                migrationReport.skipped.length
              )
            }}
          </h4>
          <ul class="flex flex-col gap-1 mb-0 list-none ltr:ml-0 rtl:mr-0">
            <li
              v-for="item in migrationReport.skipped"
              :key="item.rule_id"
              class="text-sm text-n-slate-11"
            >
              {{
                $t('FLOWS.MIGRATE.SKIPPED_ITEM', {
                  name: item.name,
                  reason: item.reason,
                })
              }}
            </li>
          </ul>
        </section>
        <p
          v-if="
            !migrationReport.migrated.length && !migrationReport.skipped.length
          "
          class="mb-0 text-sm text-n-slate-11"
        >
          {{ $t('FLOWS.MIGRATE.NOTHING') }}
        </p>
      </div>
    </Dialog>

    <Dialog
      ref="importDialogRef"
      :title="$t('FLOWS.IMPORT.UNRESOLVED_TITLE')"
      :description="$t('FLOWS.IMPORT.UNRESOLVED_DESCRIPTION')"
      :cancel-button-label="$t('FLOWS.IMPORT.CLOSE')"
      :confirm-button-label="$t('FLOWS.IMPORT.OPEN_EDITOR')"
      @confirm="openImportedFlow"
    >
      <ul class="flex flex-col gap-1 mb-0 list-none ltr:ml-0 rtl:mr-0">
        <li
          v-for="(item, index) in importResult.unresolved"
          :key="`${item.kind}-${item.id}-${index}`"
          class="text-sm text-n-slate-12"
        >
          {{
            $t('FLOWS.IMPORT.UNRESOLVED_ITEM', {
              kind: kindLabel(item.kind),
              name: item.name || item.id,
            })
          }}
        </li>
      </ul>
    </Dialog>
  </SettingsLayout>
</template>
