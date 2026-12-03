// Turns the FeatureAccess catalog (GET access_profiles/catalog) into what the editor draws.
// Every rule (defaults, ceiling, requirements) comes from the server.

export const BASE_ROLES = ['agent', 'manager'];

export const grantableCapabilities = (capabilities, baseRole) =>
  capabilities.filter(capability => capability.grantable_to.includes(baseRole));

export const defaultsFor = (capabilities, baseRole) =>
  Object.fromEntries(
    grantableCapabilities(capabilities, baseRole).map(capability => [
      capability.key,
      capability.defaults[baseRole],
    ])
  );

// The value of each capability of a profile: what it stores, else the role default.
export const valuesFor = (capabilities, baseRole, permissions = {}) => {
  const defaults = defaultsFor(capabilities, baseRole);
  return Object.fromEntries(
    Object.entries(defaults).map(([key, value]) => [
      key,
      key in permissions ? permissions[key] : value,
    ])
  );
};

// The requirements of a capability that are off, which keep it from applying.
export const missingRequirements = (capability, values) =>
  capability.requires.filter(required => !values[required]);

export const groupedCapabilities = (groups, capabilities, baseRole) => {
  const grantable = grantableCapabilities(capabilities, baseRole);
  return groups
    .map(group => ({
      group,
      capabilities: grantable.filter(capability => capability.group === group),
    }))
    .filter(entry => entry.capabilities.length);
};

// i18n keys cannot carry dots, so "contacts.view_pii" becomes "CONTACTS_VIEW_PII".
export const capabilityKey = key => key.replace(/\./g, '_').toUpperCase();

// The default "Gerente" profile is what a manager without a profile holds, so only administrators
// change it.
export const defaultProfileReadOnly = (profile, currentRole) =>
  !!profile?.default &&
  profile.base_role === 'manager' &&
  currentRole !== 'administrator';
