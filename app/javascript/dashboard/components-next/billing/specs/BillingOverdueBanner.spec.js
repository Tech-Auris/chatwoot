import { ref } from 'vue';
import { mount } from '@vue/test-utils';
import BillingOverdueBanner from '../BillingOverdueBanner.vue';

const role = ref('administrator');

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => `${key} ${JSON.stringify(params || {})}`,
  }),
}));

vi.mock('dashboard/composables/useAdmin', async () => {
  const { computed } = await import('vue');
  return {
    useAdmin: () => ({
      isAdmin: computed(() => role.value === 'administrator'),
      isManager: computed(() => role.value === 'manager'),
    }),
  };
});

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
  mount(BillingOverdueBanner, { props: { account } });
const banner = wrapper =>
  wrapper.find('[data-test-id="billing-overdue-banner"]');

const overdueAccount = (extra = {}) => ({
  id: 1,
  name: 'Clínica Sorriso Vivo',
  status: 'ai_disabled',
  billing_overdue_since: '2026-11-10T13:00:00Z',
  suspension_on: inDays(6),
  billing_invoice_url: 'https://invoice.stripe.com/i/abc',
  ...extra,
});

const tokenAccount = (extra = {}) => ({
  id: 1,
  name: 'Clínica Sorriso Vivo',
  status: 'active',
  billing_ai_hold_reasons: [],
  token_overdue: {
    period: '2026-11',
    amount: 81240,
    due_on: '2026-12-05',
    ai_off_on: '2026-12-11',
    ai_off: false,
    url: 'https://invoice.stripe.com/i/tokens',
  },
  ...extra,
});

describe('BillingOverdueBanner', () => {
  beforeEach(() => {
    role.value = 'administrator';
  });

  describe('the license', () => {
    it('shows the days left, the date and the payment link', () => {
      const account = overdueAccount();
      const wrapper = mountBanner(account);
      const [, month, day] = account.suspension_on.split('-');

      expect(banner(wrapper).text()).toContain(
        'BILLING_OVERDUE.BANNER.SUSPENSION_IN_DAYS'
      );
      expect(banner(wrapper).text()).toContain('"days":6');
      expect(banner(wrapper).text()).toContain(`"date":"${day}/${month}"`);
      expect(wrapper.find('a').attributes('href')).toBe(
        'https://invoice.stripe.com/i/abc'
      );
    });

    it('says the suspension is tomorrow on the last day', () => {
      const wrapper = mountBanner(overdueAccount({ suspension_on: inDays(1) }));

      expect(wrapper.text()).toContain(
        'BILLING_OVERDUE.BANNER.SUSPENSION_TOMORROW'
      );
    });

    it('is hidden once the account is suspended', () => {
      const wrapper = mountBanner(overdueAccount({ status: 'suspended' }));

      expect(banner(wrapper).exists()).toBe(false);
    });

    it('wins over the tokens', () => {
      const wrapper = mountBanner({ ...tokenAccount(), ...overdueAccount() });

      expect(wrapper.text()).toContain('BILLING_OVERDUE.BANNER.TITLE');
      expect(wrapper.text()).not.toContain('BILLING_OVERDUE.TOKENS');
    });
  });

  it('is hidden when nothing is pending', () => {
    const wrapper = mountBanner({
      status: 'active',
      billing_ai_hold_reasons: [],
    });

    expect(banner(wrapper).exists()).toBe(false);
  });

  describe('an unpaid token invoice', () => {
    it('is yellow with "Pagar agora" for admins and managers', () => {
      role.value = 'manager';
      const wrapper = mountBanner(tokenAccount());

      expect(banner(wrapper).classes()).toContain('bg-n-amber-3');
      expect(wrapper.text()).toContain('BILLING_OVERDUE.TOKENS.PENDING ');
      expect(wrapper.text()).toContain('"payUntil":"10/12"');
      expect(wrapper.find('a').attributes('href')).toBe(
        'https://invoice.stripe.com/i/tokens'
      );
      expect(wrapper.find('a').text()).toContain('BILLING_OVERDUE.TOKENS.PAY');
    });

    it('lets everyone else share it on WhatsApp', () => {
      role.value = 'agent';
      const wrapper = mountBanner(tokenAccount());
      const href = wrapper.find('a').attributes('href');

      expect(wrapper.text()).toContain('BILLING_OVERDUE.TOKENS.PENDING_SHARE');
      expect(href).toMatch(/^https:\/\/wa\.me\/\?text=/);
      expect(decodeURIComponent(href)).toContain(
        'https://invoice.stripe.com/i/tokens'
      );
    });

    it('turns red once the AI is off', () => {
      const wrapper = mountBanner(
        tokenAccount({
          status: 'ai_disabled',
          token_overdue: { ...tokenAccount().token_overdue, ai_off: true },
        })
      );

      expect(banner(wrapper).classes()).toContain('bg-n-ruby-3');
      expect(wrapper.text()).toContain('BILLING_OVERDUE.TOKENS.AI_OFF');
    });
  });

  describe('the payment method of the tokens', () => {
    it('asks admins to register the card by the day before the shutoff', () => {
      const wrapper = mountBanner(
        tokenAccount({
          token_overdue: null,
          token_payment_missing_ai_off_on: '2026-12-13',
        })
      );

      expect(wrapper.text()).toContain(
        'BILLING_OVERDUE.TOKENS.PAYMENT_MISSING'
      );
      expect(wrapper.text()).toContain('"date":"12/12"');
      expect(wrapper.find('a').attributes('href')).toContain(
        'accounts/1/settings/subscription'
      );
    });

    it('turns red once the AI is off for it', () => {
      const wrapper = mountBanner(
        tokenAccount({
          token_overdue: null,
          status: 'ai_disabled',
          billing_ai_hold_reasons: ['token_payment_missing'],
          token_payment_missing_ai_off_on: '2026-12-06',
        })
      );

      expect(banner(wrapper).classes()).toContain('bg-n-ruby-3');
      expect(wrapper.text()).toContain(
        'BILLING_OVERDUE.TOKENS.PAYMENT_MISSING_AI_OFF'
      );
    });
  });
});
