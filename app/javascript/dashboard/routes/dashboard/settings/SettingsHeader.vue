<script>
import { useAdmin } from 'dashboard/composables/useAdmin';
import BackButton from '../../../components/widgets/BackButton.vue';

export default {
  components: {
    BackButton,
  },
  props: {
    headerTitle: {
      default: '',
      type: String,
    },
    icon: {
      default: '',
      type: String,
    },
    showBackButton: { type: Boolean, default: false },
    backUrl: {
      type: [String, Object],
      default: '',
    },
    backButtonLabel: {
      type: String,
      default: '',
    },
  },
  setup() {
    const { isAdmin } = useAdmin();
    return {
      isAdmin,
    };
  },
  computed: {
    iconClass() {
      return `icon ${this.icon} header--icon`;
    },
  },
};
</script>

<template>
  <div
    class="flex justify-between items-center min-h-[3.5rem] px-6 pt-6 pb-2 bg-n-surface-1"
  >
    <h1 class="flex items-center gap-3 mb-0 text-n-slate-12">
      <BackButton
        v-if="showBackButton"
        :button-label="backButtonLabel"
        :back-url="backUrl"
      />

      <slot />
      <span
        class="text-2xl font-display font-semibold leading-tight tracking-[-0.01em] text-n-brand dark:text-n-slate-12"
      >
        {{ headerTitle }}
      </span>
    </h1>
  </div>
</template>
