import 'chart.js';
import { createApp, h } from 'vue';
import VueDOMPurifyHTML from 'vue-dompurify-html';

import PlaygroundIndex from '../superadmin_pages/views/playground/Index.vue';
import DashboardIndex from '../superadmin_pages/views/dashboard/Index.vue';
import InboxStatusIndex from '../superadmin_pages/views/reports/InboxStatus.vue';
import FollowUpAuditIndex from '../superadmin_pages/views/reports/FollowUpAudit.vue';
import HealthScoreIndex from '../superadmin_pages/views/reports/HealthScore.vue';
import FinancialProductsIndex from '../superadmin_pages/views/financial/Products.vue';
import FinancialCustomerLinksIndex from '../superadmin_pages/views/financial/CustomerLinks.vue';
import FinancialSubscriptionsIndex from '../superadmin_pages/views/financial/Subscriptions.vue';
import FinancialInvoicesIndex from '../superadmin_pages/views/financial/Invoices.vue';
import FinancialTokenBillingsIndex from '../superadmin_pages/views/financial/TokenBillings.vue';
import FinancialCouponsIndex from '../superadmin_pages/views/financial/Coupons.vue';
import FinancialPixRenewalsIndex from '../superadmin_pages/views/financial/PixRenewals.vue';
import FinancialPriceAdjustmentsIndex from '../superadmin_pages/views/financial/PriceAdjustments.vue';
import CommercialQuotesIndex from '../superadmin_pages/views/commercial/Quotes.vue';
import CommercialReservationsIndex from '../superadmin_pages/views/commercial/Reservations.vue';
import TermsAcceptancesIndex from '../superadmin_pages/views/commercial/TermsAcceptances.vue';
import TermsAcceptanceRequestsIndex from '../superadmin_pages/views/commercial/TermsAcceptanceRequestsIndex.vue';
import TermsAcceptanceRequestWizard from '../superadmin_pages/views/commercial/TermsAcceptanceRequestWizard.vue';
import TermsAcceptanceRequestReport from '../superadmin_pages/views/commercial/TermsAcceptanceRequestReport.vue';
import LoginEventsIndex from '../superadmin_pages/views/operations/LoginEvents.vue';
import AccountSecretary from '../superadmin_pages/views/accounts/AccountSecretary.vue';
import CommercialContract from '../superadmin_pages/views/commercial/Contract.vue';
import CommercialDiscounts from '../superadmin_pages/views/commercial/Discounts.vue';
import CommercialOffers from '../superadmin_pages/views/commercial/Offers.vue';

const ComponentMapping = {
  PlaygroundIndex: PlaygroundIndex,
  DashboardIndex: DashboardIndex,
  InboxStatusIndex: InboxStatusIndex,
  FollowUpAuditIndex: FollowUpAuditIndex,
  HealthScoreIndex: HealthScoreIndex,
  FinancialProductsIndex: FinancialProductsIndex,
  FinancialCustomerLinksIndex: FinancialCustomerLinksIndex,
  FinancialSubscriptionsIndex: FinancialSubscriptionsIndex,
  FinancialInvoicesIndex: FinancialInvoicesIndex,
  FinancialTokenBillingsIndex: FinancialTokenBillingsIndex,
  FinancialCouponsIndex: FinancialCouponsIndex,
  FinancialPixRenewalsIndex: FinancialPixRenewalsIndex,
  FinancialPriceAdjustmentsIndex: FinancialPriceAdjustmentsIndex,
  CommercialQuotesIndex: CommercialQuotesIndex,
  CommercialReservationsIndex: CommercialReservationsIndex,
  TermsAcceptancesIndex: TermsAcceptancesIndex,
  TermsAcceptanceRequestsIndex: TermsAcceptanceRequestsIndex,
  TermsAcceptanceRequestWizard: TermsAcceptanceRequestWizard,
  TermsAcceptanceRequestReport: TermsAcceptanceRequestReport,
  LoginEventsIndex: LoginEventsIndex,
  AccountSecretary: AccountSecretary,
  CommercialContract: CommercialContract,
  CommercialDiscounts: CommercialDiscounts,
  CommercialOffers: CommercialOffers,
};

const renderComponent = (componentName, props) => {
  const app = createApp({
    data() {
      return { props: props };
    },
    render() {
      return h(ComponentMapping[componentName], { componentData: this.props });
    },
  });

  app.use(VueDOMPurifyHTML);
  app.mount('#app');
};

document.addEventListener('DOMContentLoaded', () => {
  const element = document.getElementById('app');
  if (element) {
    const componentName = element.dataset.componentName;
    const props = JSON.parse(element.dataset.props);
    renderComponent(componentName, props);
  }
});
