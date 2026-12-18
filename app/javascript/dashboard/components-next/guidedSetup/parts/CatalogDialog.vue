<script setup>
import { onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';

// The modal of one item of blocks 3–5 (the Dashboard's DialogoDeCadastro): what is missing on the
// left of the footer, "Cancelar", "Salvar e cadastrar outro" (new items only) and "Salvar …".
// Mount it with v-if: it opens on mount and emits `cancel` when closed (Esc, outside, Cancelar).
const props = defineProps({
  title: { type: String, required: true },
  description: { type: String, default: '' },
  missing: { type: String, default: '' },
  saveLabel: { type: String, required: true },
  showSaveAnother: { type: Boolean, default: false },
  width: { type: String, default: 'lg' },
});
const emit = defineEmits(['save', 'saveAnother', 'cancel']);
const { t } = useI18n();
const dialog = ref(null);

onMounted(() => dialog.value.open());
</script>

<template>
  <Dialog
    ref="dialog"
    :title="props.title"
    :description="props.description"
    :width="props.width"
    @close="emit('cancel')"
  >
    <slot />
    <template #footer>
      <div
        class="flex flex-wrap items-center gap-2 pt-4 border-t shrink-0 border-n-weak"
      >
        <span
          class="flex-1 min-w-0 text-xs truncate text-n-slate-11"
          :title="props.missing"
        >
          {{ props.missing }}
        </span>
        <Button
          type="button"
          variant="ghost"
          color="slate"
          :label="t('GUIDED_SETUP.CATALOG.CANCEL')"
          @click="dialog.close()"
        />
        <Button
          v-if="props.showSaveAnother"
          type="button"
          variant="outline"
          color="slate"
          :disabled="!!props.missing"
          :label="t('GUIDED_SETUP.CATALOG.SAVE_ANOTHER')"
          @click="emit('saveAnother')"
        />
        <Button
          type="button"
          :disabled="!!props.missing"
          :label="props.saveLabel"
          @click="emit('save')"
        />
      </div>
    </template>
  </Dialog>
</template>
