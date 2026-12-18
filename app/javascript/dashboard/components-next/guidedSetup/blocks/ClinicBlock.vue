<script setup>
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import GuidedSetupCard from '../GuidedSetupCard.vue';
import PhoneInput from '../inputs/PhoneInput.vue';
import { useGuidedSetup } from '../useGuidedSetup';
import { CLINIC_EMAIL_MAX } from '../helpers';

// Block 1: the manager confirms what Auris has about the clinic (the account's name, contact
// e-mail, responsible and WhatsApp). Saved in the background on "Avançar".
const { t } = useI18n();
const { state } = useGuidedSetup();

const onEmail = value => {
  state.clinic.email = value.slice(0, CLINIC_EMAIL_MAX);
};
</script>

<template>
  <GuidedSetupCard>
    <div class="flex flex-col gap-6">
      <Input
        v-model="state.clinic.name"
        :label="`${t('GUIDED_SETUP.CLINIC_FORM.NAME')} *`"
        :message="t('GUIDED_SETUP.CLINIC_FORM.NAME_HELP')"
      />
      <Input
        :model-value="state.clinic.email"
        type="email"
        :maxlength="CLINIC_EMAIL_MAX"
        :label="`${t('GUIDED_SETUP.CLINIC_FORM.EMAIL')} *`"
        :placeholder="t('GUIDED_SETUP.CLINIC_FORM.EMAIL_PLACEHOLDER')"
        :message="t('GUIDED_SETUP.CLINIC_FORM.EMAIL_HELP')"
        @update:model-value="onEmail"
      />
      <div class="grid gap-6 sm:grid-cols-2">
        <Input
          v-model="state.clinic.responsible"
          :label="`${t('GUIDED_SETUP.CLINIC_FORM.RESPONSIBLE')} *`"
          :message="t('GUIDED_SETUP.CLINIC_FORM.RESPONSIBLE_HELP')"
        />
        <div class="flex flex-col gap-1">
          <label
            for="guided-setup-whatsapp"
            class="mb-0.5 text-heading-3 text-n-slate-12"
          >
            {{ `${t('GUIDED_SETUP.CLINIC_FORM.WHATSAPP')} *` }}
          </label>
          <PhoneInput
            id="guided-setup-whatsapp"
            v-model="state.clinic.whatsapp"
            :placeholder="t('GUIDED_SETUP.CLINIC_FORM.WHATSAPP_PLACEHOLDER')"
          />
        </div>
      </div>
    </div>
  </GuidedSetupCard>
</template>
