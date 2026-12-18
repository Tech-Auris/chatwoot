<script setup>
import { useI18n } from 'vue-i18n';

// A fake app screen for the welcome slides: icon rail, secondary menu, top bar and content.
// Nothing here reads data or navigates.
defineProps({
  rail: { type: Number, default: 0 },
  title: { type: String, required: true },
  items: { type: Array, required: true },
  active: { type: String, required: true },
  help: { type: Boolean, default: false },
});

const { t } = useI18n();

const RAIL = [
  'i-lucide-layout-dashboard',
  'i-lucide-sparkles',
  'i-lucide-building-2',
  'i-lucide-map-pin',
  'i-lucide-users',
];
</script>

<template>
  <div
    class="flex w-full max-w-[47.5rem] h-[18rem] mx-auto overflow-hidden text-[13px] rounded-2xl outline outline-1 outline-n-weak bg-n-solid-1 text-n-slate-12"
  >
    <div class="flex flex-col items-center w-12 gap-1.5 py-2.5 bg-n-solid-3">
      <span
        v-for="(icon, index) in RAIL"
        :key="icon"
        class="grid size-8 place-items-center rounded-[10px] text-n-slate-11"
        :class="{ 'bg-n-solid-1 text-n-brand': index === rail }"
      >
        <span :class="icon" class="size-[18px]" />
      </span>
    </div>
    <div
      class="hidden sm:flex flex-col w-[10.5rem] gap-0.5 py-2.5 pl-2 bg-n-solid-2"
    >
      <div
        class="px-2.5 py-1.5 mb-2 mr-2 font-semibold rounded-[10px] bg-n-solid-1"
      >
        {{ title }}
      </div>
      <div
        v-for="item in items"
        :key="item.label"
        class="flex items-center gap-2.5 px-2.5 py-[7px] rounded-l-xl"
        :class="
          item.label === active
            ? 'bg-n-solid-1 font-semibold shadow-sm'
            : 'opacity-85'
        "
      >
        <span
          :class="[
            item.icon,
            item.label === active ? 'text-n-brand' : 'opacity-70',
          ]"
          class="size-4"
        />
        {{ item.label }}
      </div>
    </div>
    <div class="flex flex-col flex-1 min-w-0">
      <div
        class="flex items-center gap-2 px-3 text-xs border-b h-[42px] border-n-weak"
      >
        <span
          class="inline-flex items-center gap-1.5 px-2.5 py-1 rounded-[9px] outline outline-1 outline-n-weak bg-n-alpha-1"
        >
          {{ t('CLINIC_WELCOME.ILLUSTRATIONS.FRAME.CLINIC') }}
          <span class="i-lucide-chevron-down size-3" />
        </span>
        <span
          class="hidden sm:inline-block i-lucide-chevron-right size-3 text-n-slate-11"
        />
        <span
          class="hidden sm:inline-flex items-center gap-1.5 px-2.5 py-1 rounded-[9px] outline outline-1 outline-n-weak bg-n-alpha-1"
        >
          {{ t('CLINIC_WELCOME.ILLUSTRATIONS.FRAME.ALL_UNITS') }}
          <span class="i-lucide-chevron-down size-3" />
        </span>
        <div class="flex items-center gap-2.5 ml-auto text-n-slate-11">
          <span
            class="inline-flex p-0.5 rounded-full"
            :class="{ 'ring-2 ring-n-brand ring-offset-2': help }"
          >
            <span class="i-lucide-circle-help size-[18px]" />
          </span>
          <span class="hidden md:inline">
            {{ t('CLINIC_WELCOME.ILLUSTRATIONS.FRAME.USER') }}
          </span>
          <span
            class="grid size-[26px] place-items-center rounded-full bg-n-brand text-[10px] font-semibold text-white"
          >
            {{ t('CLINIC_WELCOME.ILLUSTRATIONS.FRAME.INITIALS') }}
          </span>
        </div>
      </div>
      <div class="flex flex-col gap-2.5 p-3 overflow-hidden">
        <slot />
      </div>
    </div>
  </div>
</template>
