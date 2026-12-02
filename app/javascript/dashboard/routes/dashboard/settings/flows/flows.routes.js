import { FEATURE_FLAGS } from '../../../../featureFlags';
import { frontendURL } from '../../../../helper/URLHelper';
import SettingsWrapper from '../SettingsWrapper.vue';
import FlowsIndex from './Index.vue';
import FlowExecutionsIndex from './executions/FlowExecutionsIndex.vue';
import FlowVariablesIndex from './variables/FlowVariablesIndex.vue';

const meta = {
  featureFlag: FEATURE_FLAGS.FLOW_BUILDER,
  permissions: ['administrator', 'manager'],
};

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/settings/flows'),
      component: SettingsWrapper,
      // No keep-alive: a cached tab would keep its dialogs (teleported to the body) alive.
      props: { keepAlive: false },
      children: [
        {
          path: '',
          name: 'flows_list',
          component: FlowsIndex,
          meta,
        },
        {
          path: 'executions',
          name: 'flows_executions',
          component: FlowExecutionsIndex,
          meta,
        },
        {
          path: 'variables',
          name: 'flows_variables',
          component: FlowVariablesIndex,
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
