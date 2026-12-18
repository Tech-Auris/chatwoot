<script setup>
import { ref, computed } from 'vue';
import { OnClickOutside } from '@vueuse/components';
import { useI18n } from 'vue-i18n';

import Button from 'dashboard/components-next/button/Button.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const props = defineProps({
  type: {
    type: String,
    default: 'edit',
    validator: value => ['alert', 'edit'].includes(value),
  },
  title: {
    type: String,
    default: '',
  },
  description: {
    type: String,
    default: '',
  },
  cancelButtonLabel: {
    type: String,
    default: '',
  },
  confirmButtonLabel: {
    type: String,
    default: '',
  },
  disableConfirmButton: {
    type: Boolean,
    default: false,
  },
  isLoading: {
    type: Boolean,
    default: false,
  },
  showCancelButton: {
    type: Boolean,
    default: true,
  },
  showConfirmButton: {
    type: Boolean,
    default: true,
  },
  overflowYAuto: {
    type: Boolean,
    default: false,
  },
  width: {
    type: String,
    default: 'lg',
    validator: value => ['3xl', '2xl', 'xl', 'lg', 'md', 'sm'].includes(value),
  },
  position: {
    type: String,
    default: 'center',
    validator: value => ['center', 'top'].includes(value),
  },
  // A blocking dialog stays open regardless of ESC or click-outside — used
  // when the acknowledgment is a legal-adjacent act (terms signature) and
  // must not be dismissable by accident.
  dismissable: {
    type: Boolean,
    default: true,
  },
  // drawer: long dialog with a fixed header, a scrolling body and a bordered footer.
  layout: {
    type: String,
    default: 'default',
    validator: value => ['default', 'drawer'].includes(value),
  },
});

const emit = defineEmits(['confirm', 'close']);

const { t } = useI18n();

const dialogRef = ref(null);
const dialogContentRef = ref(null);
const isOpen = ref(false);

const maxWidthClass = computed(() => {
  const classesMap = {
    '7xl': 'max-w-7xl',
    '5xl': 'max-w-5xl',
    '3xl': 'max-w-3xl',
    '2xl': 'max-w-2xl',
    xl: 'max-w-xl',
    lg: 'max-w-lg',
    md: 'max-w-md',
    sm: 'max-w-sm',
  };

  return classesMap[props.width] ?? 'max-w-md';
});

const isDrawer = computed(() => props.layout === 'drawer');

const positionClass = computed(() =>
  props.position === 'top' ? 'dialog-position-top' : ''
);

const open = () => {
  isOpen.value = true;
  dialogRef.value?.showModal();
};

// When the parent asks us to close programmatically, we need to bypass
// the "blocking dialog" reopener below — otherwise a `dismissable=false`
// dialog would never close on its own once the parent said so, and the
// user would see an empty modal after the queue drains (Operations
// Notifications hit exactly this: acknowledging the last notification
// left the empty dialog on screen because the reopener fired on the
// programmatic close event too).
let isClosingProgrammatically = false;

const close = () => {
  isClosingProgrammatically = true;
  emit('close');
  dialogRef.value?.close();
  isOpen.value = false;
};

// The native `close` event fires for programmatic `.close()` AND for user
// gestures (ESC on a dismissable dialog, or a form submit inside it). We
// only defend against the user gesture — a blocking dialog is defined
// by "the user cannot dismiss it", not "nobody can".
const handleDialogClose = e => {
  if (isClosingProgrammatically) {
    isClosingProgrammatically = false;
    return;
  }
  if (!props.dismissable) {
    // ESC on a blocking dialog: re-open it so the gesture is a no-op.
    dialogRef.value?.showModal();
    return;
  }
  if (e.target === dialogRef.value) close();
};

// Only close on click-outside if this dialog is the topmost one.
// If another dialog (e.g. ProseMirror prompt) is open on top, ignore.
const handleClickOutside = () => {
  if (!props.dismissable) return;
  const dialogs = document.querySelectorAll('dialog[open]');
  if (dialogs[dialogs.length - 1] === dialogRef.value) close();
};

const confirm = () => {
  emit('confirm');
};

defineExpose({ open, close });
</script>

<template>
  <TeleportWithDirection to="body">
    <dialog
      ref="dialogRef"
      class="w-full max-h-[90vh] transition-all duration-300 ease-in-out shadow-lg rounded-xl"
      :class="[
        maxWidthClass,
        positionClass,
        overflowYAuto ? 'overflow-y-auto' : 'overflow-hidden',
      ]"
      @close.prevent="handleDialogClose"
    >
      <OnClickOutside @trigger="handleClickOutside">
        <form
          ref="dialogContentRef"
          class="flex flex-col w-full max-h-[90vh] overflow-hidden text-start align-middle transition-all duration-300 ease-in-out transform border border-n-weak bg-n-surface-1 shadow-lg rounded-xl"
          :class="isDrawer ? 'gap-0 p-0' : 'gap-4 p-6'"
          @submit.prevent="confirm"
          @click.stop
        >
          <div
            v-if="title || description"
            class="flex flex-col gap-1.5 flex-shrink-0"
            :class="{ 'px-6 pt-6 pb-3': isDrawer }"
          >
            <h3
              class="text-lg font-semibold leading-none tracking-tight text-n-slate-12"
            >
              {{ title }}
            </h3>
            <slot name="description">
              <p v-if="description" class="mb-0 text-sm text-n-slate-11">
                {{ description }}
              </p>
            </slot>
          </div>
          <div
            class="flex-1 min-h-0 overflow-y-auto"
            :class="{ 'px-6 py-2': isDrawer }"
          >
            <slot v-if="isOpen" />
          </div>
          <!-- Dialog content will be injected here -->
          <div
            v-if="$slots.footer || showCancelButton || showConfirmButton"
            :class="
              isDrawer
                ? 'flex-shrink-0 border-t border-n-weak bg-n-surface-1 px-6 py-4'
                : 'contents'
            "
          >
            <slot name="footer">
              <div
                v-if="showCancelButton || showConfirmButton"
                class="flex items-center justify-between w-full gap-3 flex-shrink-0"
              >
                <Button
                  v-if="showCancelButton"
                  variant="faded"
                  color="slate"
                  :label="cancelButtonLabel || t('DIALOG.BUTTONS.CANCEL')"
                  class="w-full"
                  type="button"
                  @click="close"
                />
                <Button
                  v-if="showConfirmButton"
                  :color="type === 'edit' ? 'blue' : 'ruby'"
                  :label="confirmButtonLabel || t('DIALOG.BUTTONS.CONFIRM')"
                  class="w-full"
                  :is-loading="isLoading"
                  :disabled="disableConfirmButton || isLoading"
                  type="submit"
                />
              </div>
            </slot>
          </div>
        </form>
      </OnClickOutside>
    </dialog>
  </TeleportWithDirection>
</template>

<style scoped>
dialog::backdrop {
  @apply bg-[rgb(0_0_0/0.8)];
}

.dialog-position-top {
  margin-top: clamp(2rem, 5vh, 5rem);
  margin-bottom: auto;
}
</style>
