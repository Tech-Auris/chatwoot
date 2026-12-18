<script setup>
import { computed } from 'vue';
import { CHARACTERS, GUEST_SHEETS } from '../../engine/layout';
import { useAvatarArt } from '../../composables/useAvatarArt';

// The face of an AI teammate wherever it shows in the chat: the same
// character as on the map (the look the clinic picked in the editor, else the
// default one), head and shoulders in a circle. While the art loads, or where
// the art is not available, the initial shows instead.
const props = defineProps({
  // A teammate of the config (`persona`, `name`, `avatar`, `origin`).
  member: { type: Object, required: true },
  size: { type: Number, default: 32 },
});

const { face } = useAvatarArt();

const look = computed(() => {
  if (props.member.avatar?.sheet || props.member.avatar?.body) {
    return props.member.avatar;
  }
  const sheet =
    CHARACTERS[props.member.persona]?.sheet ||
    (props.member.origin === 'clinic' ? GUEST_SHEETS[0] : null);
  return sheet ? { sheet } : null;
});
const src = computed(() => (look.value ? face(look.value) : ''));
// Tailwind sizes only (no inline styles).
const SIZES = {
  20: 'size-5',
  24: 'size-6',
  28: 'size-7',
  32: 'size-8',
  36: 'size-9',
  40: 'size-10',
  64: 'size-16',
};
const sizeClass = computed(() => SIZES[props.size] || SIZES[32]);
</script>

<template>
  <span
    class="grid overflow-hidden rounded-full shrink-0 place-items-center bg-n-alpha-2 text-n-slate-12"
    :class="sizeClass"
    data-test="agent-avatar"
  >
    <img
      v-if="src"
      :src="src"
      :alt="member.name"
      class="size-full [image-rendering:pixelated]"
    />
    <span v-else class="text-xs font-semibold">
      {{ member.name.charAt(0) }}
    </span>
  </span>
</template>
