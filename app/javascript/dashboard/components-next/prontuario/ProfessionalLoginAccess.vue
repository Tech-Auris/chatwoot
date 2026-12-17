<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { useErpPlan } from 'dashboard/composables/useErpPlan';
import ProfessionalsAPI from 'dashboard/api/professionals';
import Button from 'dashboard/components-next/button/Button.vue';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import UpgradeInviteDialog from 'dashboard/components-next/prontuario/UpgradeInviteDialog.vue';

// The professional's Acesso tab: an administrator gives the professional a login
// to their own agenda and patients (an invite by e-mail) or removes it, keeping
// the record. On the Free plan it carries a padlock and opens the upgrade invite.
const props = defineProps({
  professional: { type: Object, required: true },
});
const emit = defineEmits(['changed']);

const { t } = useI18n();
const { isFree } = useErpPlan();
const currentRole = useMapGetter('getCurrentRole');
const isAdmin = computed(() => currentRole.value === 'administrator');

const email = ref('');
const saving = ref(false);
const revokeDialog = ref(null);
const upgradeInvite = ref(null);

const status = computed(() => props.professional.access?.status || 'none');
const STATUS_CLASS = {
  none: 'bg-n-alpha-2 text-n-slate-11',
  invited: 'bg-n-amber-3 text-n-amber-11',
  active: 'bg-n-teal-3 text-n-teal-11',
};

const run = async (request, message) => {
  saving.value = true;
  try {
    const { data } = await request();
    emit('changed', data.payload);
    useAlert(message);
    return true;
  } catch (error) {
    useAlert(
      error.response?.data?.message || t('PROFESSIONAL_PORTAL.ACCESS.ERROR')
    );
    return false;
  } finally {
    saving.value = false;
  }
};

const grant = async () => {
  const address = email.value.trim();
  const done = await run(
    () => ProfessionalsAPI.grantAccess(props.professional.id, address),
    t('PROFESSIONAL_PORTAL.ACCESS.GRANTED', { email: address })
  );
  if (done) email.value = '';
};

const revoke = async () => {
  await run(
    () => ProfessionalsAPI.revokeAccess(props.professional.id),
    t('PROFESSIONAL_PORTAL.ACCESS.REVOKED')
  );
  revokeDialog.value.close();
};
</script>

<template>
  <div class="flex flex-col gap-4">
    <p class="m-0 text-sm text-n-slate-11">
      {{ t('PROFESSIONAL_PORTAL.ACCESS.DESCRIPTION') }}
    </p>

    <div v-if="isFree" class="flex flex-wrap items-center gap-3">
      <span class="text-sm text-n-slate-11">
        {{ t('PROFESSIONAL_PORTAL.ACCESS.LOCKED') }}
      </span>
      <Button
        :label="t('PROFESSIONAL_PORTAL.ACCESS.GRANT')"
        icon="i-lucide-lock"
        size="sm"
        @click="upgradeInvite.open('professional_login')"
      />
    </div>

    <template v-else>
      <div class="flex flex-wrap items-center gap-2">
        <span
          class="px-2 text-xs font-medium leading-5 rounded"
          :class="STATUS_CLASS[status]"
        >
          {{ t(`PROFESSIONAL_PORTAL.ACCESS.STATUS.${status.toUpperCase()}`) }}
        </span>
        <span v-if="professional.access?.email" class="text-sm text-n-slate-12">
          {{ professional.access.email }}
        </span>
      </div>

      <p v-if="!isAdmin" class="m-0 text-sm text-n-slate-11">
        {{ t('PROFESSIONAL_PORTAL.ACCESS.ADMIN_ONLY') }}
      </p>
      <div v-else-if="status === 'none'" class="flex flex-wrap items-end gap-2">
        <Input
          v-model="email"
          type="email"
          class="min-w-72"
          :label="t('PROFESSIONAL_PORTAL.ACCESS.EMAIL')"
          :disabled="!professional.id"
        />
        <Button
          :label="t('PROFESSIONAL_PORTAL.ACCESS.GRANT')"
          size="sm"
          :is-loading="saving"
          :disabled="!professional.id || !email.trim()"
          @click="grant"
        />
      </div>
      <Button
        v-else
        class="self-start"
        :label="t('PROFESSIONAL_PORTAL.ACCESS.REVOKE')"
        variant="outline"
        color="ruby"
        size="sm"
        @click="revokeDialog.open()"
      />
    </template>

    <Dialog
      ref="revokeDialog"
      type="alert"
      :title="t('PROFESSIONAL_PORTAL.ACCESS.REVOKE')"
      :description="
        t('PROFESSIONAL_PORTAL.ACCESS.REVOKE_CONFIRM', {
          name: professional.name,
        })
      "
      :confirm-button-label="t('PROFESSIONAL_PORTAL.ACCESS.REVOKE')"
      :is-loading="saving"
      @confirm="revoke"
    />
    <UpgradeInviteDialog ref="upgradeInvite" />
  </div>
</template>
