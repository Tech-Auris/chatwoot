<script setup>
import { computed, onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import BaseSettingsHeader from '../components/BaseSettingsHeader.vue';
import SettingsLayout from '../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import DropdownMenu from 'dashboard/components-next/dropdown-menu/DropdownMenu.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import { BaseTable } from 'dashboard/components-next/table';
import FlowRow from './components/FlowRow.vue';
import FolderRow from './components/FolderRow.vue';
import FlowFiltersPopover from './components/FlowFiltersPopover.vue';
import NewFlowDialog from './NewFlowDialog.vue';
import FlowsTabs from './components/FlowsTabs.vue';
import {
  SORTS,
  allTags,
  downloadJsonFile,
  filterFlows,
  folderContents,
  folderOptions,
  folderPath,
  sortFlows,
  totalExecutions,
} from './helpers';

const STATUSES = ['draft', 'active', 'paused', 'testing'];
const PAGE_SIZE = 20;

const { t, te } = useI18n();
const store = useStore();
const route = useRoute();
const router = useRouter();

const flows = useMapGetter('flows/getFlows');
const uiFlags = useMapGetter('flows/getUIFlags');
const inboxes = useMapGetter('inboxes/getInboxes');
const folders = useMapGetter('flows/getFolders');

const searchQuery = ref('');
const statusFilter = ref('');
const tagFilter = ref([]);
const showArchived = ref(false);
// Archived flows (like n8n's) only show with the filter, also in the folders' counts.
const listedFlows = computed(() =>
  showArchived.value
    ? flows.value
    : flows.value.filter(flow => !flow.archived_at)
);
const sortBy = ref('updated');

const newFlowDialogRef = ref(null);
const confirmDialogRef = ref(null);
const importDialogRef = ref(null);

const confirmation = ref({ title: '', description: '', confirmLabel: '' });
const isConfirming = ref(false);
let pendingConfirmation = null;

const importResult = ref({ flow: null, unresolved: [] });

const statusOptions = computed(() => [
  { value: '', label: t('FLOWS.FILTERS.ALL_STATUSES') },
  ...STATUSES.map(status => ({
    value: status,
    label: t(`FLOWS.STATUS.${status.toUpperCase()}`),
  })),
]);

const sortOptions = computed(() =>
  SORTS.map(sort => ({
    value: sort,
    label: t(`FLOWS.FILTERS.SORT.${sort.toUpperCase()}`),
  }))
);

const tagOptions = computed(() => allTags(flows.value));
const filterByTag = tag => {
  if (!tagFilter.value.includes(tag))
    tagFilter.value = [...tagFilter.value, tag];
};

// Folders, kept in the URL (?folder=ID) so a reload or "back" stays in them.
// Searching or filtering looks through every folder and lists flows only.
const currentFolderId = computed(() =>
  route.query?.folder ? Number(route.query.folder) : null
);
const breadcrumb = computed(() =>
  folderPath(folders.value, currentFolderId.value)
);
const isFiltering = computed(() =>
  Boolean(
    searchQuery.value.trim() || statusFilter.value || tagFilter.value.length
  )
);
const contents = computed(() =>
  folderContents(folders.value, listedFlows.value, currentFolderId.value)
);

const visibleFolders = computed(() =>
  isFiltering.value ? [] : sortFlows(contents.value.folders, sortBy.value)
);
const visibleFlows = computed(() =>
  sortFlows(
    filterFlows(isFiltering.value ? listedFlows.value : contents.value.flows, {
      query: searchQuery.value,
      status: statusFilter.value,
      tags: tagFilter.value,
      archived: showArchived.value,
    }),
    sortBy.value
  )
);

const rows = computed(() => [
  ...visibleFolders.value.map(folder => ({
    key: `folder-${folder.id}`,
    folder,
  })),
  ...visibleFlows.value.map(flow => ({ key: `flow-${flow.id}`, flow })),
]);

const currentPage = ref(1);
const pageRows = computed(() =>
  rows.value.slice(
    (currentPage.value - 1) * PAGE_SIZE,
    currentPage.value * PAGE_SIZE
  )
);
watch(
  [searchQuery, statusFilter, tagFilter, showArchived, sortBy, currentFolderId],
  () => {
    currentPage.value = 1;
  }
);

const itemsCount = folder => {
  const inside = folderContents(folders.value, listedFlows.value, folder.id);
  return inside.folders.length + inside.flows.length;
};

const openFolder = folder => {
  router.push({
    query: { ...route.query, folder: folder ? folder.id : undefined },
  });
};

const tableHeaders = computed(() => [
  t('FLOWS.TABLE_HEADER.NAME'),
  t('FLOWS.TABLE_HEADER.TRIGGER'),
  t('FLOWS.TABLE_HEADER.INBOXES'),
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

// Like n8n: archiving stops the flow and takes it out of the list; deleting is only for an
// archived one, so nobody deletes a flow in use by mistake.
const archiveFlow = flow => {
  const count = totalExecutions(flow);
  askConfirmation({
    title: t('FLOWS.ARCHIVE.TITLE', { name: flow.name }),
    description: count
      ? `${t('FLOWS.ARCHIVE.DESCRIPTION')} ${t('FLOWS.ARCHIVE.WITH_EXECUTIONS', { count }, count)}`
      : t('FLOWS.ARCHIVE.DESCRIPTION'),
    confirmLabel: t('FLOWS.ARCHIVE.CONFIRM'),
    onConfirm: async () => {
      await store.dispatch('flows/archive', flow.id);
      useAlert(t('FLOWS.ARCHIVE.SUCCESS'));
    },
  });
};

const unarchiveFlow = async flow => {
  try {
    await store.dispatch('flows/unarchive', flow.id);
    useAlert(t('FLOWS.ARCHIVE.UNARCHIVED'));
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const deleteFlow = flow => {
  askConfirmation({
    title: t('FLOWS.DELETE.TITLE', { name: flow.name }),
    description: t('FLOWS.DELETE.DESCRIPTION'),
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

// "Nova pasta" (from the arrow next to "Novo fluxo") and "Renomear"
const showNewMenu = ref(false);
const newMenuItems = computed(() => [
  {
    label: t('FLOWS.FOLDERS.NEW'),
    action: 'folder',
    icon: 'i-lucide-folder-plus',
  },
]);
const folderDialogRef = ref(null);
const folderName = ref('');
const renamingFolder = ref(null);

const openFolderDialog = (folder = null) => {
  showNewMenu.value = false;
  renamingFolder.value = folder;
  folderName.value = folder?.name || '';
  folderDialogRef.value?.open();
};

const saveFolder = async () => {
  const name = folderName.value.trim();
  if (!name) return;
  try {
    if (renamingFolder.value) {
      await store.dispatch('flows/renameFolder', {
        id: renamingFolder.value.id,
        name,
      });
      useAlert(t('FLOWS.FOLDERS.RENAMED'));
    } else {
      await store.dispatch('flows/createFolder', {
        name,
        parent_id: currentFolderId.value,
      });
      useAlert(t('FLOWS.FOLDERS.CREATED'));
    }
    folderDialogRef.value?.close();
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const deleteFolder = folder => {
  const parent = folders.value.find(item => item.id === folder.parent_id);
  askConfirmation({
    title: t('FLOWS.FOLDERS.DELETE_TITLE', { name: folder.name }),
    description: t('FLOWS.FOLDERS.DELETE_DESCRIPTION', {
      parent: parent?.name || t('FLOWS.FOLDERS.ROOT'),
    }),
    confirmLabel: t('FLOWS.FOLDERS.DELETE'),
    onConfirm: async () => {
      await store.dispatch('flows/deleteFolder', folder.id);
      useAlert(t('FLOWS.FOLDERS.DELETED'));
    },
  });
};

const onFolderAction = ({ action, folder }) => {
  if (action === 'rename') openFolderDialog(folder);
  else deleteFolder(folder);
};

// "Mover para pasta"
const ROOT_OPTION = '';
const moveDialogRef = ref(null);
const movingFlow = ref(null);
const moveTarget = ref(ROOT_OPTION);
const moveOptions = computed(() => [
  { value: ROOT_OPTION, label: t('FLOWS.FOLDERS.NO_FOLDER') },
  ...folderOptions(folders.value).map(option => ({
    ...option,
    value: String(option.value),
  })),
]);

const openMoveDialog = flow => {
  movingFlow.value = flow;
  moveTarget.value = flow.folder_id ? String(flow.folder_id) : ROOT_OPTION;
  moveDialogRef.value?.open();
};

const moveFlow = async () => {
  const folderId = moveTarget.value ? Number(moveTarget.value) : null;
  try {
    await store.dispatch('flows/update', {
      id: movingFlow.value.id,
      folder_id: folderId,
    });
    const label = moveOptions.value.find(
      option => option.value === moveTarget.value
    )?.label;
    useAlert(t('FLOWS.FOLDERS.MOVED', { folder: label }));
    moveDialogRef.value?.close();
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

const ROW_ACTIONS = {
  move: openMoveDialog,
  duplicate: duplicateFlow,
  export: exportFlow,
  test: flow => changeStatus(flow, 'testing'),
  activate: flow => changeStatus(flow, 'active'),
  stop: stopExecutions,
  archive: archiveFlow,
  unarchive: unarchiveFlow,
  delete: deleteFlow,
};

const onRowAction = ({ action, flow }) => ROW_ACTIONS[action]?.(flow);

const kindLabel = kind => {
  const key = `FLOWS.IMPORT.KINDS.${kind}`;
  return te(key) ? t(key) : kind;
};

// "Importar JSON" lives in the Novo fluxo dialog; the flow lands in the open folder.
const importFile = async file => {
  let exportedFlow;
  try {
    exportedFlow = JSON.parse(await file.text());
  } catch {
    useAlert(t('FLOWS.IMPORT.INVALID_FILE'));
    return;
  }

  try {
    const result = await store.dispatch('flows/import', {
      flow: exportedFlow,
      folderId: currentFolderId.value,
    });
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
  store.dispatch('flows/getFolders');
  store.dispatch('inboxes/get');
});
</script>

<template>
  <SettingsLayout
    :is-loading="uiFlags.isFetching && !flows.length"
    :loading-message="$t('FLOWS.LOADING')"
    :no-records-found="!flows.length && !folders.length"
    :no-records-message="$t('FLOWS.EMPTY')"
  >
    <template #header>
      <div class="flex items-start justify-between w-full gap-4">
        <div class="flex flex-col flex-1 min-w-0">
          <BaseSettingsHeader
            :title="$t('FLOWS.HEADER')"
            :description="$t('FLOWS.DESCRIPTION')"
          />
          <FlowsTabs />
        </div>
        <div
          v-on-clickaway="() => (showNewMenu = false)"
          class="relative flex items-center shrink-0"
        >
          <Button
            :label="$t('FLOWS.ACTIONS.NEW')"
            icon="i-lucide-plus"
            size="sm"
            class="ltr:!rounded-r-none rtl:!rounded-l-none"
            @click="newFlowDialogRef?.open()"
          />
          <Button
            icon="i-lucide-chevron-down"
            size="sm"
            class="ltr:!rounded-l-none rtl:!rounded-r-none border-s border-n-brand/40"
            :title="$t('FLOWS.FOLDERS.NEW_MENU')"
            @click="showNewMenu = !showNewMenu"
          />
          <DropdownMenu
            v-if="showNewMenu"
            :menu-items="newMenuItems"
            class="w-48 mt-1 ltr:right-0 rtl:left-0 top-full"
            @action="openFolderDialog()"
          />
        </div>
      </div>
      <div class="flex items-center justify-between w-full gap-3 mt-4">
        <nav
          class="flex flex-wrap items-center min-w-0 gap-1 text-sm"
          data-test="flows-breadcrumb"
        >
          <template v-if="breadcrumb.length && !isFiltering">
            <button
              type="button"
              class="!px-1 !py-0.5 text-n-slate-11 hover:text-n-slate-12"
              @click="openFolder(null)"
            >
              {{ $t('FLOWS.FOLDERS.ROOT') }}
            </button>
            <template v-for="(folder, index) in breadcrumb" :key="folder.id">
              <span class="text-n-slate-9">/</span>
              <button
                type="button"
                class="!px-1 !py-0.5"
                :class="
                  index === breadcrumb.length - 1
                    ? 'text-n-slate-12 font-medium'
                    : 'text-n-slate-11 hover:text-n-slate-12'
                "
                @click="openFolder(folder)"
              >
                {{ folder.name }}
              </button>
            </template>
          </template>
        </nav>
        <div class="flex items-center gap-2 shrink-0">
          <Input
            v-model="searchQuery"
            :placeholder="$t('FLOWS.SEARCH_PLACEHOLDER')"
            size="sm"
            type="search"
            class="group w-56 [&>input]:ltr:!pl-8 [&>input]:rtl:!pr-8 [&>input]:!rounded-[0.625rem]"
          >
            <template #prefix>
              <span
                class="absolute top-1/2 -translate-y-1/2 i-lucide-search text-n-slate-11 group-focus-within:text-n-brand size-3.5 ltr:left-2.5 rtl:right-2.5"
              />
            </template>
          </Input>
          <Select v-model="sortBy" :options="sortOptions" />
          <FlowFiltersPopover
            v-model:tags="tagFilter"
            v-model:status="statusFilter"
            v-model:archived="showArchived"
            :tag-options="tagOptions"
            :status-options="statusOptions"
          />
        </div>
      </div>
    </template>
    <template #body>
      <BaseTable
        :headers="tableHeaders"
        :items="pageRows"
        :no-data-message="
          isFiltering ? $t('FLOWS.NO_RESULTS') : $t('FLOWS.FOLDERS.EMPTY')
        "
      >
        <template #row="{ items }">
          <template v-for="row in items" :key="row.key">
            <FolderRow
              v-if="row.folder"
              :folder="row.folder"
              :items-count="itemsCount(row.folder)"
              @open="openFolder"
              @action="onFolderAction"
            />
            <FlowRow
              v-else
              :flow="row.flow"
              :inboxes="inboxes"
              @edit="openEditor"
              @toggle="onToggle"
              @action="onRowAction"
              @tag="filterByTag"
            />
          </template>
        </template>
      </BaseTable>
      <PaginationFooter
        v-if="rows.length > PAGE_SIZE"
        v-model:current-page="currentPage"
        :total-items="rows.length"
        :items-per-page="PAGE_SIZE"
        class="!px-0 mt-4"
      />
    </template>

    <NewFlowDialog
      ref="newFlowDialogRef"
      :folder-id="currentFolderId"
      :is-importing="uiFlags.isImporting"
      @created="openEditor"
      @import="importFile"
    />

    <Dialog
      ref="folderDialogRef"
      :title="
        renamingFolder
          ? $t('FLOWS.FOLDERS.RENAME_TITLE')
          : $t('FLOWS.FOLDERS.CREATE_TITLE')
      "
      :confirm-button-label="
        renamingFolder ? $t('FLOWS.FOLDERS.SAVE') : $t('FLOWS.FOLDERS.CREATE')
      "
      :disable-confirm-button="!folderName.trim()"
      @confirm="saveFolder"
    >
      <Input
        v-model="folderName"
        :label="$t('FLOWS.FOLDERS.NAME_LABEL')"
        :placeholder="$t('FLOWS.FOLDERS.NAME_PLACEHOLDER')"
        autofocus
        @enter="saveFolder"
      />
    </Dialog>

    <Dialog
      ref="moveDialogRef"
      :title="$t('FLOWS.FOLDERS.MOVE_TITLE', { name: movingFlow?.name || '' })"
      :confirm-button-label="$t('FLOWS.FOLDERS.MOVE_CONFIRM')"
      @confirm="moveFlow"
    >
      <Select
        v-model="moveTarget"
        :options="moveOptions"
        class="!w-full [&>select]:w-full"
      />
    </Dialog>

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
