<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter, useStore } from 'dashboard/composables/store';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import Select from 'dashboard/components-next/select/Select.vue';

const emit = defineEmits(['created']);

const { t } = useI18n();
const store = useStore();

const templates = useMapGetter('flows/getTemplates');
const uiFlags = useMapGetter('flows/getUIFlags');

const dialogRef = ref(null);
const name = ref('');
const description = ref('');
const template = ref('');
const showNameError = ref(false);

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
  name.value = '';
  description.value = '';
  template.value = '';
  showNameError.value = false;
  store.dispatch('flows/getTemplates').catch(() => {});
  dialogRef.value?.open();
};

const create = async () => {
  if (!name.value.trim()) {
    showNameError.value = true;
    return;
  }

  try {
    const flow = await store.dispatch('flows/create', {
      name: name.value.trim(),
      description: description.value.trim(),
      ...(template.value ? { template: template.value } : {}),
    });
    dialogRef.value?.close();
    emit('created', flow);
  } catch (error) {
    useAlert(error?.response?.data?.error || t('FLOWS.API.ERROR'));
  }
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
      <Input
        v-model="name"
        :label="$t('FLOWS.NEW.NAME_LABEL')"
        :placeholder="$t('FLOWS.NEW.NAME_PLACEHOLDER')"
        :message="
          showNameError && !name.trim() ? $t('FLOWS.NEW.NAME_ERROR') : ''
        "
        :message-type="showNameError && !name.trim() ? 'error' : 'info'"
        autofocus
      />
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
    </div>
  </Dialog>
</template>
