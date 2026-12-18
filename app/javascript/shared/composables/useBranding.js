/**
 * Composable for branding-related utilities
 * Provides methods to customize text with installation-specific branding
 */
import { useMapGetter } from 'dashboard/composables/store.js';

// Product names the copy is written with: upstream strings say "Chatwoot",
// ours say "Auris" (older ones "AurisChat").
const PRODUCT_NAME_REGEX = /\b(?:Chatwoot|AurisChat|Auris)\b/g;

export function useBranding() {
  const globalConfig = useMapGetter('globalConfig/get');
  /**
   * Replaces the product name in text with the installation name from global
   * config (Super Admin › INSTALLATION_NAME), so a rename needs no deploy.
   * An install still on the stock "Chatwoot" name keeps the text as written.
   * @param {string} text - The text to process
   * @returns {string} - Text with the product name replaced by installation name
   */
  const replaceInstallationName = text => {
    if (!text) return text;

    const installationName = globalConfig.value?.installationName;
    if (!installationName || installationName === 'Chatwoot') return text;

    return text.replace(PRODUCT_NAME_REGEX, () => installationName);
  };

  return {
    replaceInstallationName,
  };
}
