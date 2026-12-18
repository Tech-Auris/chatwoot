<script setup>
import { useSlots } from 'vue';
import { useRouter } from 'vue-router';
import CustomBrandPolicyWrapper from 'dashboard/components/CustomBrandPolicyWrapper.vue';
import { getHelpUrlForFeature } from '../../../../helper/featureHelper';
import Button from 'dashboard/components-next/button/Button.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import Input from 'dashboard/components-next/input/Input.vue';

// Settings page heading in the Dashboard PageHeader look: optional back link,
// display title + description on the left, actions on the right, then a
// toolbar row (tabs, search, filters, count) above the list.
const props = defineProps({
  title: {
    type: String,
    required: true,
  },
  description: {
    type: String,
    default: '',
  },
  linkText: {
    type: String,
    default: '',
  },
  featureName: {
    type: String,
    default: '',
  },
  backButtonLabel: {
    type: String,
    default: '',
  },
  searchPlaceholder: {
    type: String,
    default: '',
  },
  // Pages whose search matches longer things (numbers, sites) ask for more room.
  wideSearch: {
    type: Boolean,
    default: false,
  },
});

const slots = useSlots();
const router = useRouter();

const searchQuery = defineModel('searchQuery', { type: String, default: '' });

const helpURL = getHelpUrlForFeature(props.featureName);
</script>

<template>
  <div class="flex flex-col w-full gap-4">
    <header class="flex flex-col gap-1 w-full">
      <div v-if="backButtonLabel" class="ltr:-ml-2 rtl:-mr-2">
        <Button
          ghost
          slate
          sm
          icon="i-lucide-arrow-left"
          :label="backButtonLabel"
          @click="router.back()"
        />
      </div>
      <div class="flex items-start justify-between w-full gap-4">
        <div class="min-w-0 flex-1">
          <h1
            v-if="title"
            class="mb-0 text-2xl font-display font-semibold leading-tight tracking-[-0.01em] text-n-brand dark:text-n-slate-12 break-words"
          >
            {{ title }}
          </h1>
          <p
            v-if="description || $slots.description"
            class="mt-1 mb-0 max-w-3xl text-sm text-n-slate-11 line-clamp-5 sm:line-clamp-none"
          >
            <slot name="description">{{ description }}</slot>
          </p>
          <CustomBrandPolicyWrapper :show-on-custom-branded-instance="false">
            <a
              v-if="helpURL && linkText"
              :href="helpURL"
              target="_blank"
              rel="noopener noreferrer"
              class="items-center hidden gap-1 mt-1 text-sm font-medium sm:inline-flex w-fit text-n-blue-11 hover:underline"
            >
              {{ linkText }}
              <Icon
                icon="i-lucide-chevron-right"
                class="flex-shrink-0 text-n-blue-11 size-4"
              />
            </a>
          </CustomBrandPolicyWrapper>
        </div>
        <div v-if="slots.actions" class="flex items-center gap-3 shrink-0">
          <slot name="actions" />
        </div>
      </div>
    </header>
    <div
      v-if="searchPlaceholder || slots.tabs || slots.filters || slots.count"
      class="flex flex-wrap items-center gap-2 min-w-0"
    >
      <slot name="tabs" />
      <Input
        v-if="searchPlaceholder"
        v-model="searchQuery"
        :placeholder="searchPlaceholder"
        class="group min-w-0 hidden sm:flex flex-1"
        :class="wideSearch ? 'max-w-md' : 'max-w-sm'"
        custom-input-class="!ps-8"
        size="sm"
        type="search"
      >
        <template #prefix>
          <Icon
            icon="i-lucide-search"
            class="absolute top-1/2 -translate-y-1/2 start-2.5 size-4 text-n-slate-11 group-focus-within:text-n-brand pointer-events-none"
          />
        </template>
      </Input>
      <!-- Filters that narrow the search, shown after it. -->
      <slot name="filters" />
      <div
        v-if="slots.count"
        class="flex items-center ltr:ml-auto rtl:mr-auto text-sm text-n-slate-11"
      >
        <slot name="count" />
      </div>
    </div>
  </div>
</template>
