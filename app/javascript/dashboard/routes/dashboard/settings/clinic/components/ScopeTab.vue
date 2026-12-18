<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';
import TextArea from 'dashboard/components-next/textarea/TextArea.vue';
import FieldHelp from 'dashboard/components-next/fieldHelp/FieldHelp.vue';
import ListEditor from './ListEditor.vue';
import PolicyList from './PolicyList.vue';
import {
  DIFFERENTIAL_CATEGORIES,
  INFRASTRUCTURE_ITEMS,
  LIMITS,
} from '../helpers';

defineProps({ disabled: { type: Boolean, default: false } });

const form = defineModel({ type: Object, required: true });
const { t } = useI18n();

const categoryOptions = computed(() =>
  DIFFERENTIAL_CATEGORIES.map(value => ({
    value,
    label: t(`CLINIC_SETTINGS.DIFFERENTIAL_CATEGORIES.${value.toUpperCase()}`),
  }))
);

const addFacility = () => {
  form.value.other_facilities.push({ name: '', description: '' });
};
const addDifferential = () => {
  form.value.differentials.push({ category: 'other', text: '' });
};
</script>

<template>
  <div class="flex flex-col gap-6">
    <section class="flex flex-col gap-2">
      <span class="text-sm font-medium text-n-slate-12">
        {{ t('CLINIC_SETTINGS.SCOPE.AUTOMATIC') }}
        <FieldHelp help-key="UNIT.SCOPE" />
      </span>
      <div class="flex flex-wrap gap-2">
        <span
          v-for="category in form.scope_categories"
          :key="category"
          class="px-2 py-0.5 text-xs rounded-md bg-n-slate-3 text-n-slate-12"
        >
          {{ category }}
        </span>
        <span
          v-if="!form.scope_categories.length"
          class="text-xs text-n-slate-11"
        >
          —
        </span>
      </div>
    </section>
    <ListEditor
      v-model="form.other_scope_items"
      :label="t('CLINIC_SETTINGS.SCOPE.OTHER_ITEMS')"
      help-key="UNIT.SCOPE"
      :max="50"
      :disabled="disabled"
    />
    <PolicyList
      v-model:state="form.not_performed_state"
      v-model:rules="form.not_performed"
      :label="t('CLINIC_SETTINGS.SCOPE.NOT_PERFORMED')"
      help-key="UNIT.NOT_PERFORMED"
      :disabled="disabled"
    />

    <section class="flex flex-col gap-3">
      <h3 class="text-sm font-semibold text-n-slate-12">
        {{ t('CLINIC_SETTINGS.SCOPE.INFRASTRUCTURE') }}
        <FieldHelp help-key="UNIT.INFRASTRUCTURE" />
      </h3>
      <div class="grid grid-cols-1 gap-3 md:grid-cols-3">
        <label
          v-for="item in INFRASTRUCTURE_ITEMS"
          :key="item"
          class="flex items-center gap-3 text-sm text-n-slate-12"
        >
          <Switch v-model="form.infrastructure[item]" :disabled="disabled" />
          {{ t(`CLINIC_SETTINGS.INFRASTRUCTURE.${item.toUpperCase()}`) }}
        </label>
      </div>
      <div
        v-for="(facility, index) in form.other_facilities"
        :key="index"
        class="grid grid-cols-1 gap-2 md:grid-cols-[1fr_2fr_auto]"
      >
        <Input
          v-model="facility.name"
          :placeholder="t('CLINIC_SETTINGS.SCOPE.FACILITY_NAME')"
          :disabled="disabled"
        />
        <Input
          v-model="facility.description"
          :placeholder="t('CLINIC_SETTINGS.SCOPE.FACILITY_DESCRIPTION')"
          :disabled="disabled"
        />
        <Button
          v-if="!disabled"
          icon="i-lucide-trash-2"
          variant="ghost"
          color="slate"
          size="sm"
          @click="form.other_facilities.splice(index, 1)"
        />
      </div>
      <Button
        v-if="!disabled"
        class="self-start"
        :label="t('CLINIC_SETTINGS.SCOPE.ADD_FACILITY')"
        icon="i-lucide-plus"
        variant="link"
        size="sm"
        @click="addFacility"
      />
    </section>

    <section class="flex flex-col gap-3">
      <div class="flex items-center justify-between">
        <h3 class="text-sm font-semibold text-n-slate-12">
          {{ t('CLINIC_SETTINGS.SCOPE.DIFFERENTIALS') }}
          <FieldHelp help-key="UNIT.DIFFERENTIALS" />
        </h3>
        <span class="text-xs text-n-slate-11">
          {{
            t('CLINIC_SETTINGS.LIST.COUNT', {
              n: form.differentials.length,
              max: LIMITS.differentials,
            })
          }}
        </span>
      </div>
      <p class="text-xs text-n-slate-11">
        {{ t('CLINIC_SETTINGS.SCOPE.DIFFERENTIALS_HINT') }}
      </p>
      <div
        v-for="(item, index) in form.differentials"
        :key="index"
        class="grid grid-cols-1 gap-2 md:grid-cols-[12rem_1fr_auto]"
      >
        <Select
          v-model="item.category"
          class="self-start !w-full [&>select]:w-full"
          :options="categoryOptions"
          :disabled="disabled"
        />
        <TextArea
          v-model="item.text"
          :max-length="LIMITS.differentialText"
          show-character-count
          :disabled="disabled"
        />
        <Button
          v-if="!disabled"
          icon="i-lucide-trash-2"
          variant="ghost"
          color="slate"
          size="sm"
          @click="form.differentials.splice(index, 1)"
        />
      </div>
      <Button
        v-if="!disabled && form.differentials.length < LIMITS.differentials"
        class="self-start"
        :label="t('CLINIC_SETTINGS.SCOPE.ADD_DIFFERENTIAL')"
        icon="i-lucide-plus"
        variant="link"
        size="sm"
        @click="addDifferential"
      />
    </section>
  </div>
</template>
