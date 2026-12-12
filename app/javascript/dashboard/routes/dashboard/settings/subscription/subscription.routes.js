import { frontendURL } from '../../../../helper/URLHelper';

import SettingsWrapper from '../SettingsWrapper.vue';
import Index from './Index.vue';

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/subscription'),
      component: SettingsWrapper,
      children: [
        {
          path: '',
          name: 'subscription_settings_index',
          meta: {
            permissions: ['administrator', 'manager'],
          },
          component: Index,
        },
      ],
    },
  ],
};
