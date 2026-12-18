<script setup>
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';

// "Uso do plano" and "Pendências do cadastro", side by side.
defineProps({
  planUsage: { type: Array, required: true },
  pendingCount: { type: Number, required: true },
});

const emit = defineEmits(['open', 'showPending']);

const { t } = useI18n();

// The settings tab each plan line opens.
const PLAN_TABS = { units: 'units', professionals: 'professionals' };
</script>

<template>
  <div class="grid grid-cols-1 gap-3 lg:grid-cols-2">
    <section
      data-tour="tile-primeiro"
      class="flex flex-col gap-3 p-5 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
    >
      <h2 class="flex items-center gap-2 text-xs font-semibold text-n-slate-11">
        <span class="i-lucide-credit-card size-4" />
        {{ t('CLINIC_OVERVIEW.PLAN_USAGE.TITLE') }}
      </h2>
      <ul class="flex flex-col gap-1.5 m-0 p-0 list-none">
        <li v-for="line in planUsage" :key="line.key">
          <component
            :is="PLAN_TABS[line.key] ? 'button' : 'div'"
            type="button"
            class="flex items-baseline justify-between w-full gap-2 text-sm text-left"
            :class="{ 'hover:text-n-brand': PLAN_TABS[line.key] }"
            @click="
              PLAN_TABS[line.key] && emit('open', { item: PLAN_TABS[line.key] })
            "
          >
            <span class="truncate text-n-slate-11">
              {{ t(`CLINIC_OVERVIEW.PLAN_USAGE.${line.key.toUpperCase()}`) }}
            </span>
            <span class="font-semibold tabular-nums text-n-slate-12">
              {{ line.used }}
              <span v-if="line.limit" class="font-normal text-n-slate-11">
                {{ t('CLINIC_OVERVIEW.PLAN_USAGE.OF', { limit: line.limit }) }}
              </span>
            </span>
          </component>
        </li>
      </ul>
    </section>
    <section
      class="flex flex-col gap-3 p-5 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
    >
      <h2 class="flex items-center gap-2 text-xs font-semibold text-n-slate-11">
        <span class="i-lucide-clipboard-list size-4" />
        {{ t('CLINIC_OVERVIEW.PENDING.TITLE') }}
      </h2>
      <p class="text-2xl font-bold leading-tight text-n-slate-12">
        {{
          pendingCount
            ? t('CLINIC_OVERVIEW.PENDING_COUNT', pendingCount)
            : t('CLINIC_OVERVIEW.ALL_DONE')
        }}
      </p>
      <p class="text-sm text-n-slate-11">
        {{
          pendingCount
            ? t('CLINIC_OVERVIEW.PENDING.SOME')
            : t('CLINIC_OVERVIEW.PENDING.NONE')
        }}
      </p>
      <Button
        v-if="pendingCount"
        :label="t('CLINIC_OVERVIEW.PENDING.SHOW')"
        variant="outline"
        color="slate"
        size="sm"
        class="self-start mt-auto"
        @click="emit('showPending')"
      />
    </section>
  </div>
</template>
