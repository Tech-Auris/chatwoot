<script setup>
import { watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Banner from 'dashboard/components/ui/Banner.vue';
import RetrospectiveModal from './RetrospectiveModal.vue';
import { useRetrospective, RETROSPECTIVE_YEAR } from './useRetrospective';

const { t } = useI18n();
const { isAvailable, isOpen, load, open } = useRetrospective();
const accountId = useMapGetter('getCurrentAccountId');

// Every member of the account sees it: managers, administrators and agents.
watch(
  accountId,
  id => {
    if (id) load(id);
  },
  { immediate: true }
);
</script>

<template>
  <Banner
    v-if="isAvailable"
    color-scheme="primary"
    :banner-message="
      t('RETROSPECTIVE.BANNER.MESSAGE', { year: RETROSPECTIVE_YEAR })
    "
    :action-button-label="t('RETROSPECTIVE.BANNER.ACTION')"
    action-button-icon="i-lucide-sparkles"
    action-button-variant="solid"
    has-action-button
    @primary-action="open"
  />
  <RetrospectiveModal v-if="isOpen" />
</template>
