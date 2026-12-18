<script setup>
import { useI18n } from 'vue-i18n';
import UnitForm from './UnitForm.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import { isUnitComplete, readyUnits, unitSlotDetail } from '../helpers';

// Block 2: one slot per unit the plan contracts. A slot opens the unit form; the block only
// advances with every slot filled and valid.
const { t } = useI18n();
const { state, openUnit } = useGuidedSetup();

const isReady = slot => !!slot && isUnitComplete(slot);
</script>

<template>
  <UnitForm v-if="state.unitEditing" v-model="state.unitEditing.draft" />
  <div v-else class="flex flex-col gap-4">
    <div
      class="flex items-center justify-between gap-3 px-4 py-3 border rounded-card border-n-weak bg-n-solid-1"
    >
      <p class="mb-0 text-sm text-n-slate-11">
        <span class="font-semibold tabular-nums text-n-slate-12">
          {{ readyUnits(state.slots) }}
        </span>
        {{ t('GUIDED_SETUP.UNITS_LIST.OF') }}
        <span class="font-semibold tabular-nums text-n-slate-12">
          {{ state.slots.length }}
        </span>
        {{ t('GUIDED_SETUP.UNITS_LIST.REGISTERED') }}
      </p>
      <p class="mb-0 text-xs text-n-slate-11">
        {{ t('GUIDED_SETUP.UNITS_LIST.NOTE') }}
      </p>
    </div>
    <ul class="flex flex-col gap-2 p-0 m-0 list-none">
      <li v-for="(slot, index) in state.slots" :key="index">
        <button
          type="button"
          class="flex items-center w-full gap-4 p-4 text-left transition-colors border rounded-card bg-n-solid-1 hover:bg-n-alpha-1"
          :class="isReady(slot) ? 'border-n-success/40' : 'border-n-weak'"
          @click="openUnit(index)"
        >
          <span
            class="flex items-center justify-center size-11 shrink-0 rounded-control"
            :class="
              isReady(slot)
                ? 'bg-n-success/10 text-n-success'
                : 'bg-n-blue-2 text-n-blue-11'
            "
          >
            <span
              class="size-5"
              :class="isReady(slot) ? 'i-lucide-check' : 'i-lucide-map-pin'"
            />
          </span>
          <span class="flex-1 min-w-0">
            <span class="block text-xs text-n-slate-11">
              {{ t('GUIDED_SETUP.UNITS_LIST.SLOT', { index: index + 1 }) }}
            </span>
            <span class="block text-sm font-medium truncate text-n-slate-12">
              {{
                slot?.name.trim() || t('GUIDED_SETUP.UNITS_LIST.NOT_REGISTERED')
              }}
            </span>
            <span
              v-if="slot && unitSlotDetail(slot)"
              class="mt-0.5 block text-xs truncate text-n-slate-11"
            >
              {{ unitSlotDetail(slot) }}
            </span>
          </span>
          <span
            class="flex items-center gap-1.5 text-xs font-medium shrink-0 text-n-blue-11"
          >
            <span v-if="!isReady(slot)" class="i-lucide-plus size-3.5" />
            {{
              isReady(slot)
                ? t('GUIDED_SETUP.UNITS_LIST.REVIEW')
                : t('GUIDED_SETUP.UNITS_LIST.REGISTER')
            }}
            <span class="i-lucide-chevron-right size-4 text-n-slate-11" />
          </span>
        </button>
      </li>
    </ul>
  </div>
</template>
