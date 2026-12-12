import {
  capabilityKey,
  defaultProfileReadOnly,
  defaultsFor,
  groupedCapabilities,
  missingRequirements,
  valuesFor,
} from '../helpers';

const capabilities = [
  {
    key: 'module.funnel',
    group: 'modules',
    requires: [],
    defaults: { agent: true, manager: true },
    grantable_to: ['agent', 'manager'],
  },
  {
    key: 'conversations.all_inboxes',
    group: 'conversations',
    requires: [],
    defaults: { agent: false, manager: true },
    grantable_to: ['manager'],
  },
  {
    key: 'contacts.view_pii',
    group: 'patient_data',
    requires: [],
    defaults: { agent: true, manager: true },
    grantable_to: ['agent', 'manager'],
  },
  {
    key: 'contacts.export',
    group: 'contacts',
    requires: ['contacts.view_pii'],
    defaults: { agent: false, manager: true },
    grantable_to: ['agent', 'manager'],
  },
];
const groups = ['modules', 'conversations', 'patient_data', 'contacts'];

describe('access profile helpers', () => {
  it('gives the role defaults within the role ceiling', () => {
    expect(defaultsFor(capabilities, 'agent')).toEqual({
      'module.funnel': true,
      'contacts.view_pii': true,
      'contacts.export': false,
    });
    expect(defaultsFor(capabilities, 'manager')).toHaveProperty(
      'conversations.all_inboxes',
      true
    );
  });

  it('applies what the profile stores over the defaults', () => {
    expect(
      valuesFor(capabilities, 'agent', { 'contacts.view_pii': false })
    ).toEqual({
      'module.funnel': true,
      'contacts.view_pii': false,
      'contacts.export': false,
    });
  });

  it('lists the requirements that are off', () => {
    const exportCapability = capabilities[3];

    expect(
      missingRequirements(exportCapability, { 'contacts.view_pii': false })
    ).toEqual(['contacts.view_pii']);
    expect(
      missingRequirements(exportCapability, { 'contacts.view_pii': true })
    ).toEqual([]);
  });

  it('groups in the catalog order and drops empty groups', () => {
    const grouped = groupedCapabilities(groups, capabilities, 'agent');

    expect(grouped.map(entry => entry.group)).toEqual([
      'modules',
      'patient_data',
      'contacts',
    ]);
  });

  it('builds i18n keys from capability keys', () => {
    expect(capabilityKey('contacts.view_pii')).toBe('CONTACTS_VIEW_PII');
  });
});

describe('defaultProfileReadOnly', () => {
  const managerDefault = { default: true, base_role: 'manager' };

  it('leaves the default manager profile to administrators', () => {
    expect(defaultProfileReadOnly(managerDefault, 'manager')).toBe(true);
    expect(defaultProfileReadOnly(managerDefault, 'administrator')).toBe(false);
  });

  it('lets managers edit the default agent profile and custom profiles', () => {
    expect(
      defaultProfileReadOnly({ default: true, base_role: 'agent' }, 'manager')
    ).toBe(false);
    expect(
      defaultProfileReadOnly(
        { default: false, base_role: 'manager' },
        'manager'
      )
    ).toBe(false);
  });
});
