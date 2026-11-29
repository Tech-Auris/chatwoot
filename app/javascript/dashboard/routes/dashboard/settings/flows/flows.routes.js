import { FEATURE_FLAGS } from '../../../../featureFlags';
import { frontendURL } from '../../../../helper/URLHelper';
import SettingsWrapper from '../SettingsWrapper.vue';
import FlowsIndex from './Index.vue';

const meta = {
  featureFlag: FEATURE_FLAGS.FLOW_BUILDER,
  permissions: ['administrator', 'manager'],
};

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/flows'),
      component: SettingsWrapper,
      children: [
        {
          path: '',
          name: 'flows_list',
          component: FlowsIndex,
          meta,
        },
      ],
    },
    // The editor takes the whole screen, so it skips the settings wrapper.
    {
      path: frontendURL('accounts/:accountId/settings/flows/:flowId/edit'),
      name: 'flows_edit',
      component: () => import('./editor/FlowEditor.vue'),
      meta,
    },
  ],
};
