<script setup>
import { computed, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Banner from 'dashboard/components/ui/Banner.vue';
import RetrospectiveModal from './RetrospectiveModal.vue';
import { useRetrospective, RETROSPECTIVE_YEAR } from './useRetrospective';

const { t } = useI18n();
const { isAvailable, isOpen, load, open } = useRetrospective();
const accountId = useMapGetter('getCurrentAccountId');
const role = useMapGetter('getCurrentRole');

// Managers (and administrators, for the Auris team); agents never see it.
const canSee = computed(() =>
  ['administrator', 'manager'].includes(role.value)
);

watch(
  [accountId, canSee],
  ([id, allowed]) => {
    if (id && allowed) load(id);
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
