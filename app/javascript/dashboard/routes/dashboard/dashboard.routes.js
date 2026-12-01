import settings from './settings/settings.routes';
import conversation from './conversation/conversation.routes';
import { routes as searchRoutes } from '../../modules/search/search.routes';
import { routes as contactRoutes } from './contacts/routes';
import { routes as companyRoutes } from './companies/routes';
import { routes as notificationRoutes } from './notifications/routes';
import { routes as inboxRoutes } from './inbox/routes';
import { frontendURL } from '../../helper/URLHelper';
import helpcenterRoutes from './helpcenter/helpcenter.routes';
import campaignsRoutes from './campaigns/campaigns.routes';
import marketingRoutes from './marketing/marketing.routes';
import mediaRoutes from './media/media.routes';
import scheduledMessagesRoutes from './scheduledMessages/scheduledMessages.routes';
import { routes as captainRoutes } from './captain/captain.routes';
import { routes as kanbanRoutes } from './kanban/kanban.routes';
import funnelRoutes from './funnel/funnel.routes';
import operationsNotificationsRoutes from './operationsNotifications/operationsNotifications.routes';
import releaseNotesRoutes from './releaseNotes/releaseNotes.routes';
import dashboardAppsRoutes from './dashboardApps/dashboardApps.routes';
import internalChatRoutes from './internalChat/internalChat.routes';
import virtualClinicRoutes from './virtualClinic/virtualClinic.routes';
import managementRoutes from './management/management.routes';
import simulatorRoutes from './simulator/simulator.routes';
import ticketsRoutes from './tickets/tickets.routes';
import homeRoutes from './home/home.routes';
import AppContainer from './Dashboard.vue';
import Suspended from './suspended/Index.vue';
import NoAccounts from './noAccounts/Index.vue';
import OAuthAuthorize from './oauth/Authorize.vue';
import OnboardingAccountDetails from './onboarding/Index.vue';

export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId'),
      component: AppContainer,
      children: [
        ...captainRoutes,
        ...kanbanRoutes,
        ...inboxRoutes,
        ...conversation.routes,
        ...settings.routes,
        ...contactRoutes,
        ...companyRoutes,
        ...searchRoutes,
        ...notificationRoutes,
        ...helpcenterRoutes.routes,
        ...campaignsRoutes.routes,
        ...marketingRoutes.routes,
        ...mediaRoutes.routes,
        ...scheduledMessagesRoutes.routes,
        ...funnelRoutes.routes,
        ...operationsNotificationsRoutes.routes,
        ...releaseNotesRoutes.routes,
        ...dashboardAppsRoutes.routes,
        ...internalChatRoutes.routes,
        ...virtualClinicRoutes.routes,
        ...managementRoutes.routes,
        ...simulatorRoutes.routes,
        ...ticketsRoutes.routes,
        ...homeRoutes.routes,
      ],
    },
    {
      path: frontendURL('accounts/:accountId/onboarding'),
      name: 'onboarding_account_details',
      meta: {
        permissions: ['administrator', 'agent', 'custom_role'],
      },
      component: OnboardingAccountDetails,
    },
    {
      path: frontendURL('accounts/:accountId/suspended'),
      name: 'account_suspended',
      meta: {
        permissions: ['administrator', 'agent', 'custom_role'],
      },
      component: Suspended,
    },
    {
      path: frontendURL('no-accounts'),
      name: 'no_accounts',
      component: NoAccounts,
    },
    {
      path: frontendURL('oauth/consent'),
      name: 'oauth_consent',
      component: OAuthAuthorize,
    },
  ],
};
