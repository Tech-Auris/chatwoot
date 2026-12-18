<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';

// Save bar pinned to the bottom of a form page. The `meta` slot (left) takes
// the "last change" line from the activity log.
const props = defineProps({
  isDirty: { type: Boolean, default: false },
  isSaving: { type: Boolean, default: false },
  // New record: Save stays enabled while the form is still pristine.
  alwaysEnabled: { type: Boolean, default: false },
  saveLabel: { type: String, default: '' },
});

const emit = defineEmits(['save']);

const { t } = useI18n();

const isDisabled = computed(
  () => (!props.isDirty && !props.alwaysEnabled) || props.isSaving
);
</script>

<template>
  <div
    class="sticky bottom-0 z-10 flex items-center justify-between gap-4 border-t border-n-weak bg-n-surface-1 px-6 py-3"
  >
    <div class="flex items-center gap-4 min-w-0 text-xs text-n-slate-11">
      <slot name="meta" />
      <span v-if="isDirty">{{ t('STICKY_FOOTER.UNSAVED_CHANGES') }}</span>
    </div>
    <Button
      size="sm"
      icon="i-lucide-save"
      :is-loading="isSaving"
      :disabled="isDisabled"
      :label="
        isSaving
          ? t('STICKY_FOOTER.SAVING')
          : saveLabel || t('STICKY_FOOTER.SAVE')
      "
      @click="emit('save')"
    />
  </div>
</template>
