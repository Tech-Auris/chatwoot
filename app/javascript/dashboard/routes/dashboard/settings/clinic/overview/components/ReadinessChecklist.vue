<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import OverviewCard from './OverviewCard.vue';
import ReadinessBar from './ReadinessBar.vue';
import { groupItems, pendingText } from '../../readiness';

// "O que falta para a Auris ficar completa": pending items by layer, the done ones collapsed.
// `highlight` is the item asked for in `?abrirBloco=` (the guided setup will open on it).
const props = defineProps({
  items: { type: Array, required: true },
  highlight: { type: String, default: '' },
});

const emit = defineEmits(['open']);

const { t } = useI18n();

const groups = computed(() => groupItems(props.items));
const doneItems = computed(() => props.items.filter(item => item.done));
const pendingCount = computed(
  () => props.items.length - doneItems.value.length
);
const isExpanded = ref(pendingCount.value > 0);
const showDone = ref(false);

const label = key => t(`CLINIC_OVERVIEW.ITEMS.${key.toUpperCase()}.LABEL`);

const expand = () => {
  isExpanded.value = true;
};

defineExpose({ expand });
</script>

<template>
  <OverviewCard
    icon="i-lucide-circle-check"
    :title="t('CLINIC_OVERVIEW.CHECKLIST.TITLE')"
    :description="
      pendingCount
        ? t('CLINIC_OVERVIEW.PENDING_COUNT', pendingCount)
        : t('CLINIC_OVERVIEW.ALL_DONE')
    "
  >
    <template #actions>
      <Button
        :label="
          isExpanded
            ? t('CLINIC_OVERVIEW.CHECKLIST.COLLAPSE')
            : t('CLINIC_OVERVIEW.CHECKLIST.EXPAND')
        "
        :icon="isExpanded ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
        variant="ghost"
        color="slate"
        size="sm"
        @click="isExpanded = !isExpanded"
      />
    </template>
    <template v-if="isExpanded">
      <p
        v-if="!pendingCount"
        class="px-3 py-2 text-sm rounded-lg bg-n-teal-3 text-n-teal-11"
      >
        {{ t('CLINIC_OVERVIEW.CHECKLIST.COMPLETE') }}
      </p>
      <p v-else class="text-xs text-n-slate-11">
        {{ t('CLINIC_OVERVIEW.CHECKLIST.HINT') }}
      </p>
      <div
        v-for="(group, groupIndex) in groups"
        :key="group.layer"
        class="flex flex-col gap-1"
      >
        <p class="px-2 text-xs text-n-slate-11">
          <span class="font-semibold tracking-wide uppercase">
            {{ t(`CLINIC_OVERVIEW.LAYERS.${group.layer.toUpperCase()}.TITLE`) }}
          </span>
          {{
            t(`CLINIC_OVERVIEW.LAYERS.${group.layer.toUpperCase()}.DESCRIPTION`)
          }}
          ·
          {{ t('CLINIC_OVERVIEW.LAYERS.PENDING', group.pending.length) }}
        </p>
        <button
          v-for="(item, index) in group.pending"
          :key="item.key"
          :data-tour="groupIndex || index ? undefined : 'checklist-item'"
          type="button"
          class="flex items-center gap-3 px-2 py-2 text-left rounded-lg hover:bg-n-alpha-1"
          :class="{
            'bg-n-alpha-2 ring-1 ring-n-brand': highlight === item.key,
          }"
          @click="emit('open', { item: item.key })"
        >
          <span class="i-lucide-circle size-5 shrink-0 text-n-slate-9" />
          <span class="flex flex-col flex-1 min-w-0">
            <span class="text-sm font-medium text-n-slate-12">{{
              label(item.key)
            }}</span>
            <span class="text-xs text-n-slate-11">{{
              pendingText(item, t)
            }}</span>
          </span>
          <ReadinessBar :value="item.percent" size="sm" class="!w-20" />
          <span class="w-10 text-xs text-right tabular-nums text-n-slate-11">
            {{ item.percent }}%
          </span>
          <span
            class="i-lucide-chevron-right size-4 shrink-0 text-n-slate-10"
          />
        </button>
      </div>
      <div v-if="doneItems.length" class="flex flex-col gap-1">
        <button
          type="button"
          class="flex items-center gap-2 px-2 text-xs text-n-slate-11 hover:text-n-slate-12"
          @click="showDone = !showDone"
        >
          <span class="i-lucide-circle-check size-4 text-n-teal-10" />
          {{ t('CLINIC_OVERVIEW.CHECKLIST.DONE', doneItems.length) }}
          ·
          {{
            showDone
              ? t('CLINIC_OVERVIEW.CHECKLIST.HIDE')
              : t('CLINIC_OVERVIEW.CHECKLIST.SHOW')
          }}
        </button>
        <template v-if="showDone">
          <button
            v-for="item in doneItems"
            :key="item.key"
            type="button"
            class="flex items-center gap-3 px-2 py-1.5 text-left rounded-lg hover:bg-n-alpha-1"
            @click="emit('open', { item: item.key })"
          >
            <span
              class="i-lucide-circle-check size-5 shrink-0 text-n-teal-10"
            />
            <span class="flex-1 text-sm line-through text-n-slate-11">{{
              label(item.key)
            }}</span>
          </button>
        </template>
      </div>
    </template>
  </OverviewCard>
</template>
