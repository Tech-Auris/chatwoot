<script setup>
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';

// The sticky footer of the guided setup: "Voltar" on the left; on the right, by priority, a
// failed background save ("Não foi possível …" + "Tentar de novo"), "Salvando em segundo plano.
// Pode seguir.", what is missing, or "Cada bloco é salvo ao avançar"; then the primary button.
const props = defineProps({
  showBack: { type: Boolean, default: true },
  backLabel: { type: String, default: '' },
  nextLabel: { type: String, default: '' },
  // What keeps the primary button disabled ('' = can advance).
  missing: { type: String, default: '' },
  isSaving: { type: Boolean, default: false },
  isBackgroundSaving: { type: Boolean, default: false },
  // { action, retry } of the first failed background save.
  failure: { type: Object, default: null },
  // The review's "Concluir e abrir o painel": green with a check.
  isLast: { type: Boolean, default: false },
});

const emit = defineEmits(['back', 'next']);
const { t } = useI18n();
</script>

<template>
  <footer
    class="px-5 py-4 border-t shrink-0 border-n-weak bg-n-c3 md:px-10 lg:rounded-b-card compacta:py-3"
  >
    <div class="flex items-center w-full max-w-4xl gap-3 mx-auto">
      <Button
        v-if="showBack"
        variant="outline"
        color="slate"
        icon="i-lucide-arrow-left"
        :label="backLabel || t('GUIDED_SETUP.FOOTER.BACK')"
        @click="emit('back')"
      />
      <div class="flex-1" />
      <p
        v-if="failure"
        class="flex items-center gap-2 text-xs text-n-ruby-11"
        role="alert"
      >
        <span class="truncate max-w-xs">
          {{ t('GUIDED_SETUP.SAVE_ERROR', { action: failure.action }) }}
        </span>
        <button
          type="button"
          class="font-medium underline underline-offset-2"
          @click="failure.retry()"
        >
          {{ t('GUIDED_SETUP.FOOTER.RETRY') }}
        </button>
      </p>
      <p
        v-else-if="isBackgroundSaving"
        class="items-center hidden gap-1.5 text-xs text-n-slate-11 sm:flex"
        role="status"
      >
        <span class="i-lucide-cloud-upload size-3.5" />
        {{ t('GUIDED_SETUP.FOOTER.BACKGROUND') }}
      </p>
      <p
        v-if="props.missing"
        class="hidden max-w-xs text-xs truncate text-n-slate-11 sm:block"
        :title="props.missing"
      >
        {{ props.missing }}
      </p>
      <p
        v-else-if="!failure && !isBackgroundSaving"
        class="items-center hidden gap-1.5 text-xs text-n-slate-11 sm:flex"
      >
        <span class="i-lucide-check size-3.5" />
        {{ t('GUIDED_SETUP.FOOTER.SAVED_ON_ADVANCE') }}
      </p>
      <Button
        size="lg"
        :color="isLast ? 'teal' : 'blue'"
        :icon="isLast ? 'i-lucide-check' : 'i-lucide-arrow-right'"
        trailing-icon
        class="min-w-36"
        :is-loading="isSaving"
        :disabled="!!props.missing || isSaving"
        :label="
          isSaving
            ? t('GUIDED_SETUP.FOOTER.SAVING')
            : nextLabel || t('GUIDED_SETUP.FOOTER.NEXT')
        "
        @click="emit('next')"
      />
    </div>
  </footer>
</template>
