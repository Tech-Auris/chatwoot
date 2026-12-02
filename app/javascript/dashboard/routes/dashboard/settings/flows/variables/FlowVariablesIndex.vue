<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import BaseSettingsHeader from '../../components/BaseSettingsHeader.vue';
import SettingsLayout from '../../SettingsLayout.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import {
  BaseTable,
  BaseTableRow,
  BaseTableCell,
} from 'dashboard/components-next/table';
import FlowsTabs from '../components/FlowsTabs.vue';

// "Variáveis" tab of the Fluxos screen: fixed values of the account that every
// flow reads as {{vars.<key>}} (n8n's $vars). Flows never change them.
const KEY_FORMAT = /^[A-Za-z_][A-Za-z0-9_]*$/;

const { t } = useI18n();
const store = useStore();

const variables = useMapGetter('flows/getVariables');
const isFetching = ref(true);

const dialogRef = ref(null);
const deleteDialogRef = ref(null);
const editing = ref(null);
const deleting = ref(null);
const form = ref({ key: '', value: '' });
const isSaving = ref(false);

const keyError = computed(() =>
  form.value.key && !KEY_FORMAT.test(form.value.key)
    ? t('FLOWS.VARIABLES.KEY_INVALID')
    : ''
);
const canSave = computed(() => form.value.key && !keyError.value);

const token = key => `{{vars.${key}}}`;

const tableHeaders = computed(() => [
  t('FLOWS.VARIABLES.TABLE.KEY'),
  t('FLOWS.VARIABLES.TABLE.VALUE'),
  t('FLOWS.VARIABLES.TABLE.USAGE'),
  '',
]);

const errorMessage = error =>
  error?.response?.data?.message ||
  error?.response?.data?.error ||
  t('FLOWS.API.ERROR');

const openDialog = (variable = null) => {
  editing.value = variable;
  form.value = { key: variable?.key || '', value: variable?.value || '' };
  dialogRef.value?.open();
};

const save = async () => {
  if (!canSave.value) return;
  isSaving.value = true;
  try {
    if (editing.value) {
      await store.dispatch('flows/updateVariable', {
        id: editing.value.id,
        ...form.value,
      });
    } else {
      await store.dispatch('flows/createVariable', form.value);
    }
    useAlert(t('FLOWS.VARIABLES.SAVED'));
    dialogRef.value?.close();
  } catch (error) {
    useAlert(errorMessage(error));
  } finally {
    isSaving.value = false;
  }
};

const askDelete = variable => {
  deleting.value = variable;
  deleteDialogRef.value?.open();
};

const confirmDelete = async () => {
  try {
    await store.dispatch('flows/deleteVariable', deleting.value.id);
    useAlert(t('FLOWS.VARIABLES.DELETED'));
    deleteDialogRef.value?.close();
  } catch (error) {
    useAlert(errorMessage(error));
  }
};

onMounted(async () => {
  try {
    await store.dispatch('flows/getVariables');
  } finally {
    isFetching.value = false;
  }
});
</script>

<template>
  <SettingsLayout
    :is-loading="isFetching"
    :loading-message="$t('FLOWS.VARIABLES.LOADING')"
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
        <Button
          :label="$t('FLOWS.VARIABLES.NEW')"
          icon="i-lucide-plus"
          size="sm"
          data-test="variables-new"
          @click="openDialog()"
        />
      </div>
      <p class="mt-4 mb-0 text-sm text-n-slate-11">
        {{ $t('FLOWS.VARIABLES.HELP', { example: token('minhaVariavel') }) }}
      </p>
    </template>
    <template #body>
      <BaseTable
        :headers="tableHeaders"
        :items="variables"
        :no-data-message="$t('FLOWS.VARIABLES.EMPTY')"
      >
        <template #row="{ items }">
          <BaseTableRow
            v-for="variable in items"
            :key="variable.id"
            :item="variable"
            data-test="variable-row"
          >
            <BaseTableCell>
              <span class="font-mono text-sm text-n-slate-12">
                {{ variable.key }}
              </span>
            </BaseTableCell>
            <BaseTableCell class="max-w-0 w-full">
              <span class="block text-sm truncate" :title="variable.value">
                {{ variable.value }}
              </span>
            </BaseTableCell>
            <BaseTableCell>
              <code class="text-xs whitespace-nowrap">
                {{ token(variable.key) }}
              </code>
            </BaseTableCell>
            <BaseTableCell align="end">
              <div class="flex justify-end gap-1">
                <Button
                  ghost
                  slate
                  xs
                  icon="i-lucide-pencil"
                  :aria-label="$t('FLOWS.VARIABLES.EDIT')"
                  @click="openDialog(variable)"
                />
                <Button
                  ghost
                  ruby
                  xs
                  icon="i-lucide-trash-2"
                  :aria-label="$t('FLOWS.VARIABLES.DELETE')"
                  @click="askDelete(variable)"
                />
              </div>
            </BaseTableCell>
          </BaseTableRow>
        </template>
      </BaseTable>
    </template>

    <Dialog
      ref="dialogRef"
      :title="
        editing ? $t('FLOWS.VARIABLES.EDIT') : $t('FLOWS.VARIABLES.CREATE')
      "
      :confirm-button-label="$t('FLOWS.VARIABLES.SAVE')"
      :disable-confirm-button="!canSave"
      :is-loading="isSaving"
      @confirm="save"
    >
      <div class="flex flex-col gap-4">
        <Input
          v-model="form.key"
          :label="$t('FLOWS.VARIABLES.KEY_LABEL')"
          :placeholder="$t('FLOWS.VARIABLES.KEY_PLACEHOLDER')"
          :message="keyError"
          :message-type="keyError ? 'error' : 'info'"
          autofocus
        />
        <TextArea
          v-model="form.value"
          :label="$t('FLOWS.VARIABLES.VALUE_LABEL')"
          :placeholder="$t('FLOWS.VARIABLES.VALUE_PLACEHOLDER')"
          auto-height
        />
      </div>
    </Dialog>

    <Dialog
      ref="deleteDialogRef"
      type="alert"
      :title="$t('FLOWS.VARIABLES.DELETE_TITLE', { key: deleting?.key || '' })"
      :description="$t('FLOWS.VARIABLES.DELETE_DESCRIPTION')"
      :confirm-button-label="$t('FLOWS.VARIABLES.DELETE')"
      @confirm="confirmDelete"
    />
  </SettingsLayout>
</template>
