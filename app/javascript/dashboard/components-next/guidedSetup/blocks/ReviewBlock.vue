<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useGuidedSetup } from '../useGuidedSetup';
import { categoryCount } from '../catalog';

// The review ("Tudo pronto para começar"): what was registered, one green card per block.
// "Concluir e abrir o painel" (footer) waits for the saves, plays the final screen and stamps the
// completion.
const { t } = useI18n();
const { state, unitOptions } = useGuidedSetup();

const cards = computed(() => {
  const { catalog, clinic } = state;
  return [
    {
      icon: 'i-lucide-building-2',
      title: clinic.name,
      text: t('GUIDED_SETUP.REVIEW.RESPONSIBLE', { name: clinic.responsible }),
    },
    {
      icon: 'i-lucide-map-pin',
      title: t('GUIDED_SETUP.REVIEW.UNITS', unitOptions.value.length),
      text: t('GUIDED_SETUP.REVIEW.UNITS_TEXT'),
    },
    {
      icon: 'i-lucide-shield-check',
      title: catalog.insurers.length
        ? t('GUIDED_SETUP.REVIEW.INSURERS', catalog.insurers.length)
        : t('GUIDED_SETUP.REVIEW.PRIVATE_ONLY'),
      text: catalog.tables.length
        ? t('GUIDED_SETUP.REVIEW.TABLES_TEXT', catalog.tables.length)
        : t('GUIDED_SETUP.REVIEW.INSURERS_TEXT'),
    },
    {
      icon: 'i-lucide-stethoscope',
      title: t('GUIDED_SETUP.REVIEW.PROCEDURES', catalog.procedures.length),
      text: t(
        'GUIDED_SETUP.REVIEW.CATEGORIES_TEXT',
        categoryCount(catalog.procedures)
      ),
    },
    {
      icon: 'i-lucide-users',
      title: t(
        'GUIDED_SETUP.REVIEW.PROFESSIONALS',
        catalog.professionals.length
      ),
      text: t('GUIDED_SETUP.REVIEW.PROFESSIONALS_TEXT'),
    },
  ];
});
</script>

<template>
  <div class="flex flex-col gap-5">
    <section
      class="flex items-start gap-3 p-5 border rounded-card border-n-success/40 bg-n-solid-1"
    >
      <span
        class="flex items-center justify-center size-11 shrink-0 rounded-control bg-n-success/10 text-n-success"
      >
        <span class="i-lucide-check size-5" />
      </span>
      <div>
        <p class="mb-0 text-sm font-medium text-n-slate-12">
          {{ t('GUIDED_SETUP.BLOCKS.REVIEW.DONE_TITLE') }}
        </p>
        <p class="mt-1 mb-0 text-sm leading-relaxed text-n-slate-11">
          {{ t('GUIDED_SETUP.BLOCKS.REVIEW.DONE_TEXT') }}
        </p>
      </div>
    </section>
    <ul class="m-0 p-0 list-none grid gap-2 sm:grid-cols-2">
      <li
        v-for="card in cards"
        :key="card.icon"
        class="flex items-center gap-3 p-4 border rounded-card border-n-success/40 bg-n-solid-1"
      >
        <span
          class="flex items-center justify-center size-11 shrink-0 rounded-control bg-n-success/10 text-n-success"
        >
          <span class="size-5" :class="card.icon" />
        </span>
        <span class="min-w-0">
          <span class="block text-sm font-medium truncate text-n-slate-12">
            {{ card.title }}
          </span>
          <span class="block text-xs truncate text-n-slate-11">
            {{ card.text }}
          </span>
        </span>
      </li>
    </ul>
  </div>
</template>
