<script setup>
import { useI18n } from 'vue-i18n';

// The review ("Tudo pronto para começar"): the next story adds the summary cards and the final
// animation; "Concluir e abrir o painel" already waits for the saves and stamps the completion.
const { t } = useI18n();
</script>

<template>
  <section
    class="flex items-start gap-3 p-6 border rounded-card border-n-success/40 bg-n-success/5"
  >
    <span class="i-lucide-circle-check-big size-5 shrink-0 text-n-success" />
    <div>
      <p class="mb-1 text-base font-semibold font-display text-n-slate-12">
        {{ t('GUIDED_SETUP.BLOCKS.REVIEW.DONE_TITLE') }}
      </p>
      <p class="mb-0 text-sm text-n-slate-11">
        {{ t('GUIDED_SETUP.BLOCKS.REVIEW.DONE_TEXT') }}
      </p>
    </div>
  </section>
</template>
