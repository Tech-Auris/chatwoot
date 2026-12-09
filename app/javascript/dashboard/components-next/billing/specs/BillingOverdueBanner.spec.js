import { mount } from '@vue/test-utils';
import BillingOverdueBanner from '../BillingOverdueBanner.vue';

const isoDate = date =>
  [
    date.getFullYear(),
    String(date.getMonth() + 1).padStart(2, '0'),
    String(date.getDate()).padStart(2, '0'),
  ].join('-');

const inDays = days => {
  const date = new Date();
  date.setDate(date.getDate() + days);
  return isoDate(date);
};

const mountBanner = account =>
  mount(BillingOverdueBanner, {
    props: { account },
    global: {
      mocks: { $t: (key, params) => `${key} ${JSON.stringify(params || {})}` },
    },
  });

const overdueAccount = (extra = {}) => ({
  status: 'ai_disabled',
  billing_overdue_since: '2026-11-10T13:00:00Z',
  suspension_on: inDays(6),
  billing_invoice_url: 'https://invoice.stripe.com/i/abc',
  ...extra,
});

describe('BillingOverdueBanner', () => {
  it('shows the days left, the date and the payment link', () => {
    const account = overdueAccount();
    const wrapper = mountBanner(account);
    const banner = wrapper.find('[data-test-id="billing-overdue-banner"]');
    const [, month, day] = account.suspension_on.split('-');

    expect(banner.exists()).toBe(true);
    expect(banner.text()).toContain(
      'BILLING_OVERDUE.BANNER.SUSPENSION_IN_DAYS'
    );
    expect(banner.text()).toContain('"days":6');
    expect(banner.text()).toContain(`"date":"${day}/${month}"`);
    expect(wrapper.find('a').attributes('href')).toBe(
      'https://invoice.stripe.com/i/abc'
    );
    expect(wrapper.find('button').exists()).toBe(false);
  });

  it('says the suspension is tomorrow on the last day', () => {
    const wrapper = mountBanner(overdueAccount({ suspension_on: inDays(1) }));

    expect(wrapper.text()).toContain(
      'BILLING_OVERDUE.BANNER.SUSPENSION_TOMORROW'
    );
  });

  it('is hidden when the account is not overdue', () => {
    const wrapper = mountBanner({
      status: 'active',
      billing_overdue_since: null,
      suspension_on: null,
    });

    expect(
      wrapper.find('[data-test-id="billing-overdue-banner"]').exists()
    ).toBe(false);
  });

  it('is hidden once the account is suspended', () => {
    const wrapper = mountBanner(overdueAccount({ status: 'suspended' }));

    expect(
      wrapper.find('[data-test-id="billing-overdue-banner"]').exists()
    ).toBe(false);
  });
});
