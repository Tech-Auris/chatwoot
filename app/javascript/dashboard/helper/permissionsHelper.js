import wootConstants from 'dashboard/constants/globals';
import { ASSIGNEE_TYPE_TAB_PERMISSIONS } from 'dashboard/constants/permissions';

export const hasPermissions = (
  requiredPermissions = [],
  availablePermissions = []
) => {
  return requiredPermissions.some(permission =>
    availablePermissions.includes(permission)
  );
};

export const getCurrentAccount = ({ accounts } = {}, accountId = null) => {
  return accounts.find(account => Number(account.id) === Number(accountId));
};

export const getUserPermissions = (user, accountId) => {
  const currentAccount = getCurrentAccount(user, accountId) || {};
  return currentAccount.permissions || [];
};

// Features this member may use (`FeatureAccess` on the server), kept apart from the native
// `permissions` so that granting one never opens a native page.
export const getFeatureAccess = (user, accountId) => {
  const currentAccount = getCurrentAccount(user, accountId) || {};
  return currentAccount.feature_access || [];
};

export const hasFeatureAccess = (user, accountId, capability) => {
  if (!capability) return true;
  return getFeatureAccess(user, accountId).includes(capability);
};

export const getUserRole = (user, accountId) => {
  const currentAccount = getCurrentAccount(user, accountId) || {};
  if (currentAccount.custom_role_id) {
    return 'custom_role';
  }

  return currentAccount.role || 'agent';
};

/**
 * Resolves which conversation assignee tabs (Mine/Unassigned/All) a user may
 * see from their `feature_access` (FeatureAccess on the server): "Unassigned"
 * needs `conversations.view_unassigned` and "All" needs
 * `conversations.view_others`. The conversation lists enforce the same rules
 * on the server (Conversations::Visibility).
 *
 * Mention/Participating views only list conversations the user is already part
 * of, so every tab stays there.
 *
 * @param {Object} params
 * @param {String} params.conversationType - Current view type (mention/participating/...).
 * @param {Array} [params.featureAccess] - Capabilities granted on the account.
 * @returns {Object} The visible subset of ASSIGNEE_TYPE_TAB_PERMISSIONS.
 */
export const getVisibleAssigneeTabPermissions = ({
  conversationType,
  featureAccess = [],
} = {}) => {
  const { MENTION, PARTICIPATING } = wootConstants.CONVERSATION_TYPE;
  if ([MENTION, PARTICIPATING].includes(conversationType)) {
    return ASSIGNEE_TYPE_TAB_PERMISSIONS;
  }

  const { unassigned, all, ...rest } = ASSIGNEE_TYPE_TAB_PERMISSIONS;
  return {
    ...rest,
    ...(featureAccess.includes('conversations.view_unassigned')
      ? { unassigned }
      : {}),
    ...(featureAccess.includes('conversations.view_others') ? { all } : {}),
  };
};

/**
 * Filters and transforms items based on user permissions.
 *
 * @param {Object} items - An object containing items to be filtered.
 * @param {Array} userPermissions - Array of permissions the user has.
 * @param {Function} getPermissions - Function to extract required permissions from an item.
 * @param {Function} [transformItem] - Optional function to transform each item after filtering.
 * @returns {Array} Filtered and transformed items.
 */
export const filterItemsByPermission = (
  items,
  userPermissions,
  getPermissions,
  transformItem = (key, item) => ({ key, ...item })
) => {
  // Helper function to check if an item has the required permissions
  const hasRequiredPermissions = item => {
    const requiredPermissions = getPermissions(item);
    return (
      requiredPermissions.length === 0 ||
      hasPermissions(requiredPermissions, userPermissions)
    );
  };

  return Object.entries(items)
    .filter(([, item]) => hasRequiredPermissions(item)) // Keep only items with required permissions
    .map(([key, item]) => transformItem(key, item)); // Transform each remaining item
};

/**
 * Whether the user may delete messages. When the account blocks deletion for
 * agents, only users with the basic agent role lose it; administrators,
 * managers and custom roles keep it. Mirrors `MessagePolicy#destroy?`, which
 * enforces the same rule on the endpoint.
 *
 * @param {Object} params
 * @param {String} params.userRole - Resolved user role for the account.
 * @param {Object} [params.accountSettings] - Account settings holding the toggle.
 * @returns {Boolean} Whether message deletion is allowed.
 */
export const canDeleteMessages = ({ userRole, accountSettings = {} } = {}) => {
  if (userRole !== 'agent') return true;

  return !accountSettings.disable_agent_message_deletion;
};
