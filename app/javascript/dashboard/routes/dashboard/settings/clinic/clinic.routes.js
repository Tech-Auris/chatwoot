import { frontendURL } from '../../../../helper/URLHelper';

import SettingsWrapper from '../SettingsWrapper.vue';
import Index from './Index.vue';
import Overview from './overview/Index.vue';

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/clinic'),
      component: SettingsWrapper,
      children: [
        {
          path: '',
          name: 'clinic_settings_index',
          meta: {
            permissions: ['administrator', 'manager', 'agent'],
          },
          component: Index,
        },
        {
          path: 'overview',
          name: 'clinic_overview_index',
          meta: {
            permissions: ['administrator', 'manager'],
          },
          component: Overview,
        },
      ],
    },
  ],
};
