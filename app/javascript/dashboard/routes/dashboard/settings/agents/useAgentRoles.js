import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { useMapGetter } from 'dashboard/composables/store';

// A manager hands out only these roles; the API refuses anything else.
const MANAGER_ASSIGNABLE_ROLES = ['manager', 'agent'];

export function useAgentRoles() {
  const { t } = useI18n();
  const currentRole = useMapGetter('getCurrentRole');
  const getCustomRoles = useMapGetter('customRole/getCustomRoles');

  const isManager = computed(() => currentRole.value === 'manager');

  const roles = computed(() => {
    const defaultRoles = [
      {
        id: 'administrator',
        name: 'administrator',
        label: t('AGENT_MGMT.AGENT_TYPES.ADMINISTRATOR'),
      },
      {
        id: 'manager',
        name: 'manager',
        label: t('AGENT_MGMT.AGENT_TYPES.MANAGER'),
      },
      {
        id: 'agent',
        name: 'agent',
        label: t('AGENT_MGMT.AGENT_TYPES.AGENT'),
      },
    ];

    if (isManager.value) {
      return defaultRoles.filter(role =>
        MANAGER_ASSIGNABLE_ROLES.includes(role.id)
      );
    }

    const customRoles = getCustomRoles.value.map(role => ({
      id: role.id,
      name: `custom_${role.id}`,
      label: role.name,
    }));

    return [...defaultRoles, ...customRoles];
  });

  return { roles, isManager };
}
