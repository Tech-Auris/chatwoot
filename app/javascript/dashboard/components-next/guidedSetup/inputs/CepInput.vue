<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import { formatCep, onlyDigits } from '../helpers';

// A CEP (00000-000, digits in the model) that looks the address up on ViaCEP from the browser as
// soon as the 8 digits are in, or with the magnifier. Emits `found` with
// { street, neighborhood, city, state }.
const props = defineProps({
  id: { type: String, default: '' },
});
const emit = defineEmits(['found']);
const cep = defineModel({ type: String, default: '' });
const { t } = useI18n();

const isSearching = ref(false);
const error = ref('');

const display = computed({
  get: () => formatCep(cep.value),
  set: value => {
    cep.value = onlyDigits(value).slice(0, 8);
  },
});

const search = async () => {
  if (cep.value.length !== 8) return;
  isSearching.value = true;
  error.value = '';
  try {
    const response = await fetch(`https://viacep.com.br/ws/${cep.value}/json/`);
    const data = await response.json();
    if (data.erro) {
      error.value = t('GUIDED_SETUP.UNIT_FORM.ZIP_NOT_FOUND');
      return;
    }
    emit('found', {
      street: data.logradouro || '',
      neighborhood: data.bairro || '',
      city: data.localidade || '',
      state: data.uf || '',
    });
  } catch {
    error.value = t('GUIDED_SETUP.UNIT_FORM.ZIP_ERROR');
  } finally {
    isSearching.value = false;
  }
};

watch(cep, (value, previous) => {
  error.value = '';
  if (value.length === 8 && value !== previous) search();
});
</script>

<template>
  <div class="flex flex-col gap-1">
    <div class="flex gap-2">
      <Input
        :id="props.id"
        v-model="display"
        inputmode="numeric"
        placeholder="00000-000"
        class="flex-1"
      />
      <Button
        type="button"
        variant="outline"
        color="slate"
        icon="i-lucide-search"
        :is-loading="isSearching"
        :disabled="cep.length !== 8"
        :aria-label="t('GUIDED_SETUP.UNIT_FORM.ZIP_SEARCH')"
        @click="search"
      />
    </div>
    <p v-if="error" class="mb-0 text-xs text-n-ruby-11">{{ error }}</p>
  </div>
</template>
