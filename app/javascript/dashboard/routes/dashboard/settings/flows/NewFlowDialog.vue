<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Button from 'dashboard/components-next/button/Button.vue';

const props = defineProps({
  folderId: { type: Number, default: null },
  isImporting: { type: Boolean, default: false },
});

const emit = defineEmits(['created', 'import']);

const { t } = useI18n();
const store = useStore();

const templates = useMapGetter('flows/getTemplates');
const uiFlags = useMapGetter('flows/getUIFlags');

const dialogRef = ref(null);
const fileInputRef = ref(null);
const description = ref('');
const template = ref('');

const startOptions = computed(() => [
  { value: '', label: t('FLOWS.NEW.BLANK') },
  ...templates.value.map(item => ({
    value: item.key,
    label: t('FLOWS.NEW.TEMPLATE_OPTION', { name: item.name }),
  })),
]);

const selectedTemplate = computed(() =>
  templates.value.find(item => item.key === template.value)
);

const open = () => {
  description.value = '';
  template.value = '';
  store.dispatch('flows/getTemplates').catch(() => {});
  dialogRef.value?.open();
};

// The name comes from the server ("Fluxo 1", "Fluxo 2"…) and is edited in the editor.
const create = async () => {
  try {
    const flow = await store.dispatch('flows/create', {
      description: description.value.trim(),
      ...(props.folderId ? { folder_id: props.folderId } : {}),
      ...(template.value ? { template: template.value } : {}),
    });
    dialogRef.value?.close();
    emit('created', flow);
  } catch (error) {
    useAlert(error?.response?.data?.error || t('FLOWS.API.ERROR'));
  }
};

const onImportFile = event => {
  const [file] = event.target.files;
  event.target.value = '';
  if (!file) return;
  dialogRef.value?.close();
  emit('import', file);
};

defineExpose({ open });
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="$t('FLOWS.NEW.TITLE')"
    :confirm-button-label="$t('FLOWS.NEW.CONFIRM')"
    :is-loading="uiFlags.isCreating"
    @confirm="create"
  >
    <div class="flex flex-col gap-4">
      <TextArea
        v-model="description"
        :label="$t('FLOWS.NEW.DESCRIPTION_LABEL')"
        :placeholder="$t('FLOWS.NEW.DESCRIPTION_PLACEHOLDER')"
        :max-length="500"
      />
      <div class="flex flex-col gap-1">
        <label class="text-sm font-medium text-n-slate-12 mb-0">
          {{ $t('FLOWS.NEW.START_FROM_LABEL') }}
        </label>
        <Select
          v-model="template"
          :options="startOptions"
          class="!w-full [&>select]:w-full"
        />
        <p
          v-if="selectedTemplate?.description"
          class="mb-0 text-sm text-n-slate-11"
        >
          {{ selectedTemplate.description }}
        </p>
      </div>
      <div class="flex items-center gap-1 text-sm text-n-slate-11">
        <span>{{ $t('FLOWS.NEW.OR_IMPORT') }}</span>
        <Button
          link
          sm
          icon="i-lucide-file-up"
          :label="$t('FLOWS.ACTIONS.IMPORT')"
          :is-loading="isImporting"
          @click="fileInputRef?.click()"
        />
        <input
          ref="fileInputRef"
          type="file"
          accept="application/json,.json"
          class="hidden"
          @change="onImportFile"
        />
      </div>
    </div>
  </Dialog>
</template>
