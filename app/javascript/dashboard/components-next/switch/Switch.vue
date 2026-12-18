<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  id: {
    type: String,
    default: undefined,
  },
  disabled: {
    type: Boolean,
    default: false,
  },
  // sm keeps the dense inbox switch; md is the Dashboard form switch (24x44).
  size: {
    type: String,
    default: 'sm',
    validator: value => ['sm', 'md'].includes(value),
  },
});

const emit = defineEmits(['change']);

const { t } = useI18n();

const modelValue = defineModel({
  type: Boolean,
  default: false,
});

const SIZE_CLASSES = {
  sm: {
    track: 'h-4 w-7',
    on: 'ltr:translate-x-3 rtl:-translate-x-3 group-active:ltr:translate-x-[6px] rtl:group-active:-translate-x-[6px]',
    thumb: 'h-3 w-3 group-active:w-[18px]',
  },
  md: {
    track: 'h-6 w-11',
    on: 'ltr:translate-x-5 rtl:-translate-x-5 group-active:ltr:translate-x-4 rtl:group-active:-translate-x-4',
    thumb: 'h-5 w-5 group-active:w-6',
  },
};

const sizeClasses = computed(() => SIZE_CLASSES[props.size]);

const updateValue = () => {
  modelValue.value = !modelValue.value;
  emit('change', !modelValue.value);
};
</script>

<template>
  <button
    :id="props.id"
    type="button"
    class="group relative rounded-full flex-shrink-0 select-none focus:outline-none focus-visible:ring-2 focus-visible:ring-n-ring focus-visible:ring-offset-2 ring-offset-n-surface-1 transition-colors duration-200 ease-in-out"
    :class="[sizeClasses.track, modelValue ? 'bg-n-brand' : 'bg-n-slate-6']"
    :disabled="props.disabled"
    role="switch"
    :aria-checked="modelValue"
    @click="updateValue"
  >
    <span class="sr-only">{{ t('SWITCH.TOGGLE') }}</span>
    <span
      class="absolute top-1/2 ltr:left-0.5 rtl:right-0.5 -translate-y-1/2 transition-transform duration-[350ms] ease-[cubic-bezier(0.34,1.56,0.64,1)]"
      :class="
        modelValue ? sizeClasses.on : 'ltr:translate-x-0 rtl:translate-x-0'
      "
    >
      <span
        class="block rounded-full bg-n-surface-1 shadow-lg transition-[width] duration-[180ms] ease-in-out"
        :class="sizeClasses.thumb"
      />
    </span>
  </button>
</template>
