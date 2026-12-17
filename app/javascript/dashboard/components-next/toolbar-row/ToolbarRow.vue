<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// Toolbar above lists: search + filters on the left, actions on the right.
// The search field shows only when `v-model:search` is bound.
defineProps({
  searchPlaceholder: { type: String, default: '' },
  searchId: { type: String, default: 'toolbar-search' },
  // Lets the search field take all the free width (no max-w-sm).
  searchFullWidth: { type: Boolean, default: false },
});

const search = defineModel('search', { type: String, default: undefined });

const { t } = useI18n();

const hasSearch = computed(() => search.value !== undefined);
</script>

<template>
  <div class="flex flex-wrap items-center gap-2">
    <div
      v-if="hasSearch"
      class="relative flex-1 min-w-[200px]"
      :class="{ 'max-w-sm': !searchFullWidth }"
    >
      <Input
        :id="searchId"
        v-model="search"
        :name="searchId"
        type="search"
        size="sm"
        :placeholder="searchPlaceholder || t('TOOLBAR_ROW.SEARCH_PLACEHOLDER')"
        custom-input-class="!ps-8"
      >
        <template #prefix>
          <Icon
            icon="i-lucide-search"
            class="absolute start-2.5 top-1/2 -translate-y-1/2 size-4 text-n-slate-11 pointer-events-none"
          />
        </template>
      </Input>
    </div>
    <div v-if="$slots.filters" class="flex items-center gap-2 flex-wrap">
      <slot name="filters" />
    </div>
    <div
      v-if="$slots.actions"
      class="ltr:ml-auto rtl:mr-auto flex items-center gap-2"
    >
      <slot name="actions" />
    </div>
  </div>
</template>
