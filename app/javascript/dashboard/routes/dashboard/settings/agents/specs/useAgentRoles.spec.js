import { describe, it, expect, vi } from 'vitest';
import { ref } from 'vue';
import { useMapGetter } from 'dashboard/composables/store';
import { useAgentRoles } from '../useAgentRoles';

vi.mock('dashboard/composables/store', () => ({ useMapGetter: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));

const mockGetters = (role, customRoles = [{ id: 7, name: 'Financeiro' }]) => {
  vi.mocked(useMapGetter).mockImplementation(name =>
    name === 'getCurrentRole' ? ref(role) : ref(customRoles)
  );
};

describe('useAgentRoles', () => {
  it('offers every role, custom ones included, to an administrator', () => {
    mockGetters('administrator');
    const { roles, isManager } = useAgentRoles();

    expect(isManager.value).toBe(false);
    expect(roles.value.map(role => role.name)).toEqual([
      'administrator',
      'manager',
      'agent',
      'custom_7',
    ]);
  });

  it('offers only manager and agent to a manager', () => {
    mockGetters('manager');
    const { roles, isManager } = useAgentRoles();

    expect(isManager.value).toBe(true);
    expect(roles.value.map(role => role.name)).toEqual(['manager', 'agent']);
  });
});
