<script setup>
import Button from 'dashboard/components-next/button/Button.vue';
import PageHeader from 'dashboard/components-next/page-header/PageHeader.vue';
import ToolbarRow from 'dashboard/components-next/toolbar-row/ToolbarRow.vue';
import ContactSortMenu from './components/ContactSortMenu.vue';
import ContactMoreActions from './components/ContactMoreActions.vue';
import ComposeConversation from 'dashboard/components-next/NewConversation/ComposeConversation.vue';

defineProps({
  showSearch: { type: Boolean, default: true },
  searchValue: { type: String, default: '' },
  headerTitle: { type: String, required: true },
  buttonLabel: { type: String, default: '' },
  activeSort: { type: String, default: 'last_activity_at' },
  activeOrdering: { type: String, default: '' },
  isSegmentsView: { type: Boolean, default: false },
  hasActiveFilters: { type: Boolean, default: false },
  isLabelView: { type: Boolean, default: false },
  isActiveView: { type: Boolean, default: false },
  canManageActiveSegment: { type: Boolean, default: true },
});

const emit = defineEmits([
  'search',
  'filter',
  'update:sort',
  'add',
  'import',
  'export',
  'createSegment',
  'deleteSegment',
]);
</script>

<template>
  <header class="sticky top-0 z-20 px-6">
    <div class="flex flex-col w-full gap-4 pt-6 pb-4 mx-auto max-w-5xl">
      <PageHeader :title="headerTitle">
        <template #actions>
          <ComposeConversation>
            <template #trigger>
              <Button :label="buttonLabel" size="sm" />
            </template>
          </ComposeConversation>
        </template>
      </PageHeader>
      <ToolbarRow
        :search="showSearch ? searchValue : undefined"
        :search-placeholder="$t('CONTACTS_LAYOUT.HEADER.SEARCH_PLACEHOLDER')"
        search-id="contacts-search"
        @update:search="emit('search', $event)"
      >
        <template #filters>
          <div
            v-if="
              !isLabelView &&
              !isActiveView &&
              (!isSegmentsView || canManageActiveSegment)
            "
            class="relative"
          >
            <Button
              id="toggleContactsFilterButton"
              :icon="
                isSegmentsView ? 'i-lucide-pen-line' : 'i-lucide-list-filter'
              "
              color="slate"
              size="sm"
              class="relative w-9"
              variant="outline"
              @click="emit('filter')"
            >
              <div
                v-if="hasActiveFilters && !isSegmentsView"
                class="absolute top-0 right-0 w-2 h-2 rounded-full bg-n-brand"
              />
            </Button>
            <slot name="filter" />
          </div>
          <Button
            v-if="
              hasActiveFilters &&
              !isSegmentsView &&
              !isLabelView &&
              !isActiveView
            "
            icon="i-lucide-save"
            color="slate"
            size="sm"
            variant="ghost"
            @click="emit('createSegment')"
          />
          <Button
            v-if="
              isSegmentsView &&
              !isLabelView &&
              !isActiveView &&
              canManageActiveSegment
            "
            icon="i-lucide-trash"
            color="slate"
            size="sm"
            variant="ghost"
            @click="emit('deleteSegment')"
          />
          <Button
            v-if="
              isSegmentsView &&
              !isLabelView &&
              !isActiveView &&
              !canManageActiveSegment
            "
            v-tooltip.bottom-end="
              $t(
                'CONTACTS_LAYOUT.HEADER.ACTIONS.FILTERS.CREATE_SEGMENT.READ_ONLY_TOOLTIP'
              )
            "
            :aria-label="
              $t(
                'CONTACTS_LAYOUT.HEADER.ACTIONS.FILTERS.CREATE_SEGMENT.READ_ONLY_TOOLTIP'
              )
            "
            icon="i-lucide-info"
            color="slate"
            size="sm"
            variant="ghost"
          />
        </template>
        <template #actions>
          <ContactSortMenu
            :active-sort="activeSort"
            :active-ordering="activeOrdering"
            @update:sort="emit('update:sort', $event)"
          />
          <ContactMoreActions
            @add="emit('add')"
            @import="emit('import')"
            @export="emit('export')"
          />
        </template>
      </ToolbarRow>
    </div>
  </header>
</template>
