<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import IllustrationFrame from './IllustrationFrame.vue';

// The fake screens of the welcome slides (the Dashboard's Ilustracoes), one per slide key.
// Icons, colors and texts are the app's, so the user recognizes the screen when they get there.
const props = defineProps({
  kind: { type: String, required: true },
});

const { t } = useI18n();
const tr = key => t(`CLINIC_WELCOME.ILLUSTRATIONS.${props.kind}.${key}`);

const BAR =
  'block w-full h-2 overflow-hidden rounded-full appearance-none bg-n-slate-4 [&::-webkit-progress-bar]:bg-n-slate-4 [&::-webkit-progress-value]:rounded-full [&::-moz-progress-bar]:rounded-full';
const AMBER_BAR = `${BAR} [&::-webkit-progress-value]:bg-n-amber-9 [&::-moz-progress-bar]:bg-n-amber-9`;
const TEAL_BAR = `${BAR} [&::-webkit-progress-value]:bg-n-teal-9 [&::-moz-progress-bar]:bg-n-teal-9`;

const flowSteps = ['UPDATE', 'LEARN', 'RECEIVE'];
const dataTiles = [
  ['2', 'UNITS'],
  ['9', 'PROFESSIONALS'],
  ['34', 'PROCEDURES'],
  ['6', 'INSURANCES'],
];
const guidedSteps = [
  ['WELCOME', 'done'],
  ['UNITS', 'current'],
  ['PROFESSIONALS', 'todo'],
  ['PROCEDURES', 'todo'],
];

// Frame props per slide, built only for the slide shown.
const FRAMES = {
  MENU: () => ({
    rail: 2,
    title: tr('TITLE'),
    active: tr('UNITS'),
    items: [
      { label: tr('GENERAL'), icon: 'i-lucide-building-2' },
      { label: tr('UNITS'), icon: 'i-lucide-map-pin' },
      { label: tr('INSURANCES'), icon: 'i-lucide-heart' },
      { label: tr('PROCEDURES'), icon: 'i-lucide-stethoscope' },
    ],
  }),
  READINESS: () => ({
    rail: 0,
    title: tr('MENU'),
    active: tr('MENU'),
    items: [{ label: tr('MENU'), icon: 'i-lucide-layout-dashboard' }],
  }),
  HELP: () => ({
    rail: 1,
    title: tr('MENU'),
    active: tr('IDENTITY'),
    help: true,
    items: [
      { label: tr('IDENTITY'), icon: 'i-lucide-sparkles' },
      { label: tr('TOOLS'), icon: 'i-lucide-wrench' },
    ],
  }),
};
const frame = computed(() => FRAMES[props.kind]?.());
</script>

<template>
  <div
    v-if="kind === 'FLOW'"
    class="flex flex-col items-center justify-center gap-3 sm:flex-row"
  >
    <template v-for="(step, index) in flowSteps" :key="step">
      <span
        v-if="index"
        class="rotate-90 i-lucide-arrow-right size-5 text-n-slate-11 sm:rotate-0"
      />
      <div
        class="min-w-[150px] px-5 py-4 text-center rounded-2xl outline outline-1 outline-n-weak bg-n-solid-1"
      >
        <b class="block text-n-slate-12">{{ tr(`${step}_TITLE`) }}</b>
        <small class="text-n-slate-11">{{ tr(`${step}_TEXT`) }}</small>
      </div>
    </template>
  </div>

  <IllustrationFrame v-else-if="kind === 'MENU'" v-bind="frame">
    <div class="p-3.5 rounded-xl outline outline-1 outline-n-weak bg-n-solid-1">
      <b>{{ tr('UNITS') }}</b>
      <div class="mt-1 text-n-slate-11">{{ tr('CARD_TEXT') }}</div>
    </div>
  </IllustrationFrame>

  <IllustrationFrame v-else-if="kind === 'READINESS'" v-bind="frame">
    <div
      class="overflow-hidden rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
    >
      <div class="px-3.5 py-2.5">
        <div class="flex items-center justify-between mb-1.5">
          <span class="font-medium">{{ tr('TITLE') }}</span>
          <b class="text-n-amber-11">{{ '72%' }}</b>
        </div>
        <progress :value="72" max="100" :class="AMBER_BAR" />
      </div>
      <div
        class="flex gap-2.5 px-3.5 py-2.5 border-t border-n-ruby-4 bg-n-ruby-2"
      >
        <span
          class="i-lucide-triangle-alert size-4 mt-0.5 shrink-0 text-n-ruby-11"
        />
        <div class="flex-1">
          <b class="font-medium text-n-ruby-11">{{ tr('ALERT') }}</b>
          <div class="mt-0.5 mb-1.5 text-[11.5px] text-n-slate-11">
            {{ tr('ALERT_HINT') }}
          </div>
          <div
            class="flex items-center gap-2 px-2 py-1.5 rounded-lg ring-2 ring-n-brand ring-offset-2"
          >
            {{ tr('ITEM') }}
            <span
              class="ml-auto i-lucide-chevron-right size-4 text-n-slate-10"
            />
          </div>
        </div>
      </div>
      <div class="flex items-center gap-2.5 px-3.5 py-2 border-t border-n-weak">
        <span class="i-lucide-map-pin size-4 text-n-slate-10" />
        <div class="flex-1">
          {{ tr('UNIT_CENTER') }}
          <small class="block text-[11px] text-n-slate-11">
            {{ tr('UNIT_CENTER_MISSING') }}
          </small>
        </div>
        <progress :value="64" max="100" class="!w-20" :class="AMBER_BAR" />
        <b class="w-10 text-right text-n-amber-11">{{ '64%' }}</b>
        <span class="i-lucide-chevron-right size-4 text-n-slate-10" />
      </div>
      <div class="flex items-center gap-2.5 px-3.5 py-2 border-t border-n-weak">
        <span class="i-lucide-map-pin size-4 text-n-slate-10" />
        <div class="flex-1">{{ tr('UNIT_NORTH') }}</div>
        <progress :value="100" max="100" class="!w-20" :class="TEAL_BAR" />
        <b class="w-10 text-right text-n-teal-11">{{ '100%' }}</b>
        <span class="i-lucide-chevron-right size-4 text-n-slate-10" />
      </div>
    </div>
  </IllustrationFrame>

  <div
    v-else-if="kind === 'DATA'"
    class="grid w-full max-w-[40rem] mx-auto gap-3.5"
  >
    <div class="grid grid-cols-2 gap-2 sm:grid-cols-4">
      <div
        v-for="[count, label] in dataTiles"
        :key="label"
        class="p-2.5 text-sm text-center rounded-xl outline outline-1 outline-n-weak bg-n-solid-1 text-n-slate-12"
      >
        <b class="block text-xl">{{ count }}</b>
        {{ tr(label) }}
      </div>
    </div>
    <div class="grid w-full max-w-[24rem] mx-auto gap-1.5 text-[13px]">
      <div
        class="max-w-[85%] justify-self-start px-3 py-2 rounded-2xl rounded-bl bg-n-solid-1 ring-1 ring-n-weak text-n-slate-12"
      >
        {{ tr('QUESTION') }}
      </div>
      <div
        class="max-w-[85%] justify-self-end px-3 py-2 text-white rounded-2xl rounded-br bg-n-brand"
      >
        {{ tr('ANSWER') }}
      </div>
    </div>
  </div>

  <div
    v-else-if="kind === 'FIELD_HELP'"
    class="grid w-full max-w-[37.5rem] mx-auto justify-items-center gap-3 text-n-slate-12"
  >
    <div
      class="w-full p-3.5 text-sm rounded-xl outline outline-1 outline-n-weak bg-n-solid-1"
    >
      <div class="flex items-center font-semibold">
        {{ tr('FIELD') }}
        <span class="inline-flex items-center gap-1 ml-1.5">
          <span
            class="inline-flex items-center justify-center rounded size-5 bg-n-alpha-2 text-n-brand ring-2 ring-n-brand ring-offset-1"
          >
            <span class="i-lucide-info size-4" />
          </span>
          <span
            class="inline-flex items-center justify-center rounded size-5 text-n-slate-11 ring-2 ring-n-brand ring-offset-1"
          >
            <span class="i-lucide-bot size-4" />
          </span>
        </span>
      </div>
      <div
        class="mt-1.5 px-2.5 py-2 rounded-[9px] outline outline-1 outline-n-weak text-n-slate-11"
      >
        {{ '40' }}
      </div>
    </div>
    <div
      class="w-full max-w-[32.5rem] p-4 text-[13px] shadow-lg rounded-2xl outline outline-1 outline-n-weak bg-n-solid-1"
    >
      <h4 class="mb-2.5 text-[15px] font-bold">{{ tr('FIELD') }}</h4>
      <div class="grid grid-cols-2 mb-2.5 p-[3px] rounded-[10px] bg-n-alpha-2">
        <span
          class="flex items-center justify-center gap-1.5 p-1.5 rounded-lg text-n-slate-11"
        >
          <span class="i-lucide-info size-3.5" />
          {{ tr('WHAT') }}
        </span>
        <span
          class="flex items-center justify-center gap-1.5 p-1.5 font-medium rounded-lg shadow-sm bg-n-solid-1"
        >
          <span class="i-lucide-bot size-3.5" />
          {{ tr('HOW') }}
        </span>
      </div>
      <p class="mb-2 text-n-slate-11">{{ tr('TEXT') }}</p>
      <div class="grid gap-1.5">
        <div
          class="max-w-[85%] justify-self-start px-3 py-2 rounded-2xl rounded-bl bg-n-alpha-2"
        >
          {{ tr('QUESTION') }}
        </div>
        <div
          class="max-w-[85%] justify-self-end px-3 py-2 text-white rounded-2xl rounded-br bg-n-brand"
        >
          {{ tr('ANSWER') }}
        </div>
      </div>
    </div>
  </div>

  <IllustrationFrame v-else-if="kind === 'HELP'" v-bind="frame">
    <div
      class="flex items-center justify-between gap-2.5 px-3 py-2 text-xs rounded-[10px] outline outline-1 outline-n-blue-6 bg-n-blue-2"
    >
      <span class="flex items-center gap-2">
        <span class="i-lucide-eye size-4 shrink-0" />
        {{ tr('NOTICE') }}
      </span>
      <span
        class="px-3 py-1 whitespace-nowrap text-[13px] rounded-lg outline outline-1 outline-n-weak bg-n-solid-1"
      >
        {{ tr('REQUEST') }}
      </span>
    </div>
    <div
      class="flex items-center self-start gap-2 px-2.5 py-1 text-xs rounded-[9px] outline outline-1 outline-n-weak text-n-slate-11"
    >
      <span class="i-lucide-search size-3.5" />
      {{ tr('SEARCH') }}
      <kbd class="px-1 text-[11px] rounded bg-n-alpha-2">
        {{ tr('SHORTCUT') }}
      </kbd>
    </div>
    <div
      class="max-w-[300px] px-3.5 py-3 text-[12.5px] text-white shadow-lg rounded-xl bg-n-brand"
    >
      <b class="block mb-0.5">{{ tr('BUBBLE_TITLE') }}</b>
      {{ tr('BUBBLE_TEXT') }}
    </div>
  </IllustrationFrame>

  <div
    v-else-if="kind === 'GUIDED'"
    class="w-full max-w-[27.5rem] p-3 mx-auto text-[13px] shadow-lg rounded-2xl outline outline-1 outline-n-weak bg-n-solid-1 text-n-slate-12"
  >
    <div class="px-3 pt-1.5 pb-2.5 font-semibold">{{ tr('TITLE') }}</div>
    <div
      v-for="[step, state] in guidedSteps"
      :key="step"
      class="flex items-center gap-2.5 px-3 py-2"
      :class="{
        'rounded-[10px] bg-n-alpha-2 font-semibold': state === 'current',
        'text-n-slate-11': state === 'todo',
      }"
    >
      <span
        class="size-[18px]"
        :class="{
          'i-lucide-circle-check text-n-teal-10': state === 'done',
          'i-lucide-circle text-n-brand': state === 'current',
          'i-lucide-circle': state === 'todo',
        }"
      />
      {{ tr(step) }}
    </div>
    <div class="px-3 pt-2.5 pb-1">
      <progress :value="72" max="100" :class="AMBER_BAR" />
      <div class="mt-1 text-[11.5px] text-n-slate-11">{{ tr('CAPTION') }}</div>
    </div>
  </div>
</template>
