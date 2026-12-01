<script setup>
import { computed } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';
import Banner from 'dashboard/components/ui/Banner.vue';

const route = useRoute();
const router = useRouter();
const { t, locale } = useI18n();
const currentUser = useMapGetter('getCurrentUser');

const deadline = computed(() => currentUser.value.mfa_setup_deadline);

const message = computed(() =>
  t('APP_GLOBAL.MFA_SETUP_PENDING', {
    date: new Date(deadline.value).toLocaleDateString(
      locale.value.replace('_', '-')
    ),
  })
);

const openMfaSettings = () => {
  router.push({
    name: 'profile_settings_mfa',
    params: { accountId: route.params.accountId },
  });
};
</script>

<!-- eslint-disable-next-line vue/no-root-v-if -->
<template>
  <Banner
    v-if="deadline"
    color-scheme="alert"
    :banner-message="message"
    :action-button-label="t('APP_GLOBAL.MFA_SETUP_ACTION')"
    action-button-icon="i-lucide-lock-keyhole"
    has-action-button
    @primary-action="openMfaSettings"
  />
</template>
