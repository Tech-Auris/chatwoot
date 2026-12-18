<script setup>
import { computed } from 'vue';
import {
  INSTAGRAM_PREFIX,
  buildInstagramUrl,
  parseInstagramHandle,
} from '../helpers';

// Instagram with the fixed https://www.instagram.com/ prefix: the user types the handle (or pastes
// a link) and the model keeps the full URL ('' when empty).
const props = defineProps({
  id: { type: String, default: '' },
  placeholder: { type: String, default: '' },
});
const url = defineModel({ type: String, default: '' });

const handle = computed(() => parseInstagramHandle(url.value));
const onInput = event => {
  url.value = buildInstagramUrl(event.target.value.slice(0, 100));
};
</script>

<template>
  <div
    class="flex items-stretch h-10 overflow-hidden rounded-lg outline outline-1 -outline-offset-1 outline-n-weak focus-within:outline-n-brand bg-n-alpha-black2"
  >
    <span
      aria-hidden="true"
      class="items-center hidden px-2.5 text-xs border-r select-none sm:flex shrink-0 border-n-weak bg-n-alpha-2 text-n-slate-11"
    >
      {{ INSTAGRAM_PREFIX }}
    </span>
    <input
      :id="props.id"
      :value="handle"
      :placeholder="placeholder"
      autocomplete="off"
      class="flex-1 min-w-0 px-3 text-sm bg-transparent border-0 reset-base !mb-0 outline-none text-n-slate-12 placeholder:text-n-slate-10"
      @input="onInput"
    />
  </div>
</template>
