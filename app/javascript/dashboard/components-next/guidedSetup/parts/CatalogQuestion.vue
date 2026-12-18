<script setup>
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';

// The question shown while a list of blocks 3–5 is empty ("A clínica …?"): "Sim, cadastrar …"
// opens the modal; "Não, avançar" moves on.
defineProps({
  title: { type: String, required: true },
  note: { type: String, default: '' },
  yesLabel: { type: String, required: true },
  icon: { type: String, required: true },
});
const emit = defineEmits(['yes', 'no']);
const { t } = useI18n();
</script>

<template>
  <section
    class="p-6 border rounded-card border-n-weak bg-n-solid-1 compacta:p-4"
  >
    <p class="mb-0 text-base font-semibold font-display text-n-slate-12">
      {{ title }}
    </p>
    <p class="max-w-2xl mt-1.5 mb-0 text-sm leading-relaxed text-n-slate-11">
      {{ note }}
    </p>
    <div class="flex flex-wrap items-center gap-2 mt-4">
      <Button :icon="icon" :label="yesLabel" @click="emit('yes')" />
      <Button
        variant="outline"
        color="slate"
        icon="i-lucide-arrow-right"
        trailing-icon
        :label="t('GUIDED_SETUP.CATALOG.NO_ADVANCE')"
        @click="emit('no')"
      />
    </div>
  </section>
</template>
