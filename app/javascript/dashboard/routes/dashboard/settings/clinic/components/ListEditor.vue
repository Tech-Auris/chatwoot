<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';

const props = defineProps({
  label: { type: String, default: '' },
  max: { type: Number, default: 10 },
  placeholder: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
  helpKey: { type: String, default: '' },
});

const items = defineModel({ type: Array, required: true });
const { t } = useI18n();

const canAdd = computed(
  () => !props.disabled && items.value.length < props.max
);

const add = () => {
  items.value = [...items.value, ''];
};
const remove = index => {
  items.value = items.value.filter((_, i) => i !== index);
};
const update = (index, value) => {
  items.value = items.value.map((item, i) => (i === index ? value : item));
};
</script>

<template>
  <div class="flex flex-col gap-2">
    <div v-if="label" class="flex items-center justify-between">
      <span class="text-sm font-medium text-n-slate-12">
        {{ label }}
        <FieldHelp v-if="helpKey" :help-key="helpKey" />
      </span>
      <span class="text-xs text-n-slate-11">
        {{ t('CLINIC_SETTINGS.LIST.COUNT', { n: items.length, max }) }}
      </span>
    </div>
    <div
      v-for="(item, index) in items"
      :key="index"
      class="flex items-center gap-2"
    >
      <Input
        class="flex-1"
        :model-value="item"
        :placeholder="placeholder"
        :disabled="disabled"
        @update:model-value="value => update(index, value)"
      />
      <Button
        v-if="!disabled"
        icon="i-lucide-trash-2"
        variant="ghost"
        color="slate"
        size="sm"
        @click="remove(index)"
      />
    </div>
    <Button
      v-if="canAdd"
      class="self-start"
      :label="t('CLINIC_SETTINGS.LIST.ADD')"
      icon="i-lucide-plus"
      variant="link"
      size="sm"
      @click="add"
    />
  </div>
</template>
