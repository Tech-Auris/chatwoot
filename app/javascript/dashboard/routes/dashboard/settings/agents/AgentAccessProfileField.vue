<script setup>
import { computed } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';

const props = defineProps({
  role: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
});

const modelValue = defineModel({ type: [Number, String], default: '' });

const accessProfiles = useMapGetter('accessProfiles/getAccessProfiles');

// Administrators never get a profile, and a profile only goes to its base role. The default
// profile of the role is the empty choice ("role default"), never assigned by itself.
const isAvailable = computed(() => ['agent', 'manager'].includes(props.role));
const roleProfiles = computed(() =>
  accessProfiles.value.filter(
    profile => profile.base_role === props.role && !profile.default
  )
);
</script>

<template>
  <div v-if="isAvailable" class="w-full">
    <label>
      {{ $t('AGENT_MGMT.ACCESS_PROFILE.LABEL') }}
      <select v-model="modelValue" :disabled="disabled">
        <option value="">{{ $t('AGENT_MGMT.ACCESS_PROFILE.DEFAULT') }}</option>
        <option
          v-for="profile in roleProfiles"
          :key="profile.id"
          :value="profile.id"
        >
          {{ profile.name }}
        </option>
      </select>
    </label>
  </div>
</template>
