<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  open: {
    type: Boolean,
    required: true,
  },
  options: {
    type: Array,
    required: true,
  },
  searchPlaceholder: {
    type: String,
    default: '',
  },
  emptyState: {
    type: String,
    default: '',
  },
  multiple: {
    type: Boolean,
    default: false,
  },
  selectedValues: {
    type: [String, Number, Array],
    default: () => [],
  },
});

const emit = defineEmits(['select', 'search']);

const { t } = useI18n();

const searchValue = defineModel('searchValue', {
  type: String,
  default: '',
});

const searchInput = ref(null);

const isSelected = option => {
  if (Array.isArray(props.selectedValues)) {
    return props.selectedValues.includes(option.value);
  }
  return option.value === props.selectedValues;
};

const onInputSearch = event => {
  searchValue.value = event.target.value;
  emit('search', event.target.value);
};

defineExpose({
  focus: () => searchInput.value?.focus(),
});
</script>

<template>
  <div
    v-show="open"
    class="absolute z-50 w-full mt-1 transition-opacity duration-200 border rounded-xl shadow-md bg-n-solid-2 border-n-weak"
  >
    <div class="relative border-b border-n-weak">
      <span
        class="absolute i-lucide-search top-3.5 size-4 left-3 text-n-slate-11"
      />
      <input
        ref="searchInput"
        :value="searchValue"
        type="search"
        :placeholder="searchPlaceholder || t('COMBOBOX.SEARCH_PLACEHOLDER')"
        class="reset-base w-full h-11 py-3 pl-10 pr-2 text-sm focus:outline-none border-none rounded-t-xl bg-transparent text-n-slate-12"
        @input="onInputSearch"
      />
    </div>
    <ul
      class="p-1 mb-0 overflow-auto max-h-60"
      role="listbox"
      :aria-multiselectable="multiple"
    >
      <li
        v-for="(option, index) in options"
        :key="`${option.value}-${index}`"
        class="flex items-center justify-between w-full gap-2 px-2 py-1.5 text-sm transition-colors duration-150 rounded-lg cursor-pointer hover:bg-n-blue-3"
        :class="{
          'bg-n-blue-3': isSelected(option),
        }"
        role="option"
        :aria-selected="isSelected(option)"
        @click.stop="emit('select', option)"
      >
        <woot-label
          v-if="option.color"
          :title="option.label"
          :color="option.color"
          variant="smooth"
          small
          class="!mb-0"
        />
        <span
          v-else
          :class="{
            'font-medium': isSelected(option),
          }"
          class="flex items-center gap-2 text-n-slate-12"
        >
          <!-- Optional coloured dot before a trailing detail, e.g.
               "Name (pt_BR) · ● Média" for a template's quality. -->
          <template v-if="option.dotClass">
            {{ option.dotLead }}
            <span
              class="size-2 rounded-full shrink-0"
              :class="option.dotClass"
            />
            {{ option.dotLabel }}
          </template>
          <template v-else>{{ option.label }}</template>
        </span>
        <!-- Optional detail after the label, e.g. a number's status badges. -->
        <component
          :is="option.trailing.component"
          v-if="option.trailing"
          v-bind="option.trailing.props"
          class="ltr:ml-auto rtl:mr-auto"
        />
        <span
          v-if="isSelected(option)"
          class="flex-shrink-0 i-lucide-check size-4 text-n-slate-11"
        />
      </li>
      <li
        v-if="options.length === 0"
        class="py-6 text-center text-sm text-n-slate-11"
      >
        {{ emptyState || t('COMBOBOX.EMPTY_STATE') }}
      </li>
    </ul>
  </div>
</template>
