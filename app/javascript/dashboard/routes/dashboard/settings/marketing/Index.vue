<script setup>
import { useI18n } from 'vue-i18n';
import GeneralSection from './GeneralSection.vue';
import IntegrationsSection from './IntegrationsSection.vue';
import ConversionEventsSection from './ConversionEventsSection.vue';
import TrackedLinksSection from './TrackedLinksSection.vue';
import { useAdmin } from 'dashboard/composables/useAdmin';

const { t } = useI18n();
const { isAdmin } = useAdmin();
</script>

<template>
  <div class="flex flex-col gap-6 p-6 w-full max-w-4xl mx-auto">
    <header class="flex flex-col gap-1">
      <h1 class="text-lg font-medium text-n-slate-12">
        {{ t('MARKETING_ANALYTICS.PAGE_TITLE') }}
      </h1>
      <p class="text-sm text-n-slate-11">
        {{ t('MARKETING_ANALYTICS.DESCRIPTION') }}
      </p>
    </header>

    <GeneralSection />
    <IntegrationsSection />
    <ConversionEventsSection />
    <TrackedLinksSection v-if="isAdmin" />
  </div>
</template>
