<script setup>
import { useI18n } from 'vue-i18n';
import Input from 'dashboard/components-next/input/Input.vue';
import FormField from './FormField.vue';

// "Sem resposta em N min": the optional output of the blocks that wait for a
// reply. Without a connection the flow's default (Configurações) applies.
const minutes = defineModel({ type: Number, default: 30 });

const { t } = useI18n();

const onUpdate = value => {
  minutes.value = value === '' ? null : Number(value);
};
</script>

<template>
  <FormField
    :label="t('FLOW_BLOCKS.COMMON.NO_REPLY_MINUTES')"
    :hint="t('FLOW_BLOCKS.COMMON.NO_REPLY_HINT')"
  >
    <Input
      :model-value="minutes ?? ''"
      type="number"
      min="1"
      size="sm"
      class="w-32"
      @update:model-value="onUpdate"
    />
  </FormField>
</template>
