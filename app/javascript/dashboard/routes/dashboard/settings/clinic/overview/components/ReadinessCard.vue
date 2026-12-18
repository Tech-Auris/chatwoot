<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import ReadinessBar from './ReadinessBar.vue';
import { BAND_CLASSES, pendingText } from '../../readiness';

// "Prontidão da Auris nesta clínica": score, the essentials that lock it and one line per unit.
const props = defineProps({
  readiness: { type: Object, required: true },
});

const emit = defineEmits(['open']);

const { t } = useI18n();

const missingEssentials = computed(() =>
  props.readiness.essentials.filter(item => !item.done)
);

const unitSubtitle = unit => {
  if (unit.next_essential)
    return t(`CLINIC_OVERVIEW.ESSENTIALS.${unit.next_essential.toUpperCase()}`);
  return unit.next_item ? pendingText(unit.next_item, t) : '';
};
</script>

<template>
  <section
    class="flex flex-col overflow-hidden rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
  >
    <div class="flex flex-col gap-2 p-4" data-tour="prontidao-barra">
      <div class="flex items-center justify-between gap-3">
        <h2 class="text-sm font-medium text-n-slate-12">
          {{ t('CLINIC_OVERVIEW.READINESS.TITLE') }}
        </h2>
        <span
          class="text-sm font-semibold tabular-nums"
          :class="BAND_CLASSES[readiness.band].text"
        >
          {{ readiness.score }}%
        </span>
      </div>
      <ReadinessBar :value="readiness.score" :band="readiness.band" />
    </div>

    <div
      v-if="readiness.locked"
      class="flex flex-col gap-2 p-4 border-t border-n-ruby-4 bg-n-ruby-2"
    >
      <div class="flex items-start gap-2">
        <span
          class="i-lucide-triangle-alert size-4 mt-0.5 shrink-0 text-n-ruby-11"
        />
        <div class="flex flex-col gap-0.5">
          <p class="text-sm font-medium text-n-ruby-11">
            {{ t('CLINIC_OVERVIEW.READINESS.LOCKED_TITLE') }}
          </p>
          <p class="text-xs text-n-slate-11">
            {{
              t('CLINIC_OVERVIEW.READINESS.LOCKED_TEXT', {
                score: readiness.raw_score,
              })
            }}
          </p>
        </div>
      </div>
      <button
        v-for="(item, index) in missingEssentials"
        :key="item.key"
        :data-tour="index ? undefined : 'essencial-item'"
        type="button"
        class="flex items-center justify-between gap-2 px-6 py-2 text-sm text-left rounded-lg text-n-slate-12 hover:bg-n-ruby-3"
        @click="emit('open', { item: item.item })"
      >
        {{ t(`CLINIC_OVERVIEW.ESSENTIALS.${item.key.toUpperCase()}`) }}
        <span class="i-lucide-chevron-right size-4 shrink-0 text-n-slate-10" />
      </button>
    </div>

    <ul
      v-if="readiness.units.length"
      class="flex flex-col border-t border-n-weak m-0 p-0 list-none"
    >
      <li v-for="(unit, index) in readiness.units" :key="unit.id">
        <button
          :data-tour="index ? undefined : 'unidade-linha'"
          type="button"
          class="flex items-center w-full gap-3 px-4 py-2.5 text-left hover:bg-n-alpha-1"
          @click="emit('open', { unitId: unit.id })"
        >
          <span class="i-lucide-map-pin size-4 shrink-0 text-n-slate-10" />
          <span class="flex flex-col flex-1 min-w-0">
            <span class="text-sm truncate text-n-slate-12">{{
              unit.name
            }}</span>
            <span class="text-xs truncate text-n-slate-11">
              {{ unitSubtitle(unit) }}
            </span>
          </span>
          <ReadinessBar
            :value="unit.score"
            :band="unit.band"
            size="sm"
            class="!w-24"
          />
          <span
            class="w-10 text-xs text-right tabular-nums"
            :class="BAND_CLASSES[unit.band].text"
          >
            {{ unit.score }}%
          </span>
        </button>
      </li>
    </ul>
  </section>
</template>
