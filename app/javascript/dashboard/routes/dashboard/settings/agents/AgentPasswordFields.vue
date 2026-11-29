<script setup>
import { computed } from 'vue';
import { useVuelidate } from '@vuelidate/core';
import { requiredIf, minLength, sameAs } from '@vuelidate/validators';
import {
  isValidPassword,
  MIN_PASSWORD_LENGTH,
} from 'shared/helpers/Validators';
import PasswordRequirements from 'v3/views/auth/signup/components/Signup/PasswordRequirements.vue';

// The password set from the dashboard. Its rules join the parent form's
// validation, so the submit button stays off while they fail.
const props = defineProps({
  required: { type: Boolean, default: false },
});

const password = defineModel('password', { type: String, default: '' });
const passwordConfirmation = defineModel('passwordConfirmation', {
  type: String,
  default: '',
});

const rules = computed(() => ({
  password: {
    required: requiredIf(() => props.required),
    minLength: minLength(MIN_PASSWORD_LENGTH),
    isValidPassword: value => !value || isValidPassword(value),
  },
  passwordConfirmation: { sameAs: sameAs(password) },
}));

const v$ = useVuelidate(rules, { password, passwordConfirmation });
</script>

<template>
  <div class="w-full">
    <div class="grid grid-cols-2 gap-3">
      <label :class="{ error: v$.password.$error }">
        {{ $t('AGENT_MGMT.PASSWORD_FIELDS.PASSWORD.LABEL') }}
        <input
          v-model="password"
          type="password"
          autocomplete="new-password"
          :placeholder="$t('AGENT_MGMT.PASSWORD_FIELDS.PASSWORD.PLACEHOLDER')"
          @blur="v$.password.$touch"
        />
      </label>
      <label :class="{ error: v$.passwordConfirmation.$error }">
        {{ $t('AGENT_MGMT.PASSWORD_FIELDS.CONFIRMATION.LABEL') }}
        <input
          v-model="passwordConfirmation"
          type="password"
          autocomplete="new-password"
          :placeholder="
            $t('AGENT_MGMT.PASSWORD_FIELDS.CONFIRMATION.PLACEHOLDER')
          "
          @blur="v$.passwordConfirmation.$touch"
        />
        <span v-if="v$.passwordConfirmation.$error" class="message">
          {{ $t('AGENT_MGMT.PASSWORD_FIELDS.CONFIRMATION.ERROR') }}
        </span>
      </label>
    </div>
    <p v-if="!required && !password" class="mb-0 -mt-2 text-xs text-n-slate-11">
      {{ $t('AGENT_MGMT.PASSWORD_FIELDS.KEEP_HINT') }}
    </p>
    <PasswordRequirements
      v-if="required || password"
      inline
      :password="password"
      class="mb-4 -mt-2"
    />
  </div>
</template>
