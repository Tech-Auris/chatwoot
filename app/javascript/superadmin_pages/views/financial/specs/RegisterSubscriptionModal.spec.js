import { mount, flushPromises } from '@vue/test-utils';
import RegisterSubscriptionModal from '../RegisterSubscriptionModal.vue';

const RESPONSES = {
  '/registration/options': {
    accounts: [{ id: 7, name: 'Clínica Antiga' }],
    products: [{ id: 'prod_plan', name: 'Plano Auris', kind: 'plan' }],
  },
  '/registration/suggestion?account_id=7': {
    suggestion: {
      billing_cycle: 'semiannual',
      due_on: '2027-01-30',
      payment_method: 'card',
      renewing: true,
      items: [
        {
          stripe_product_id: 'prod_plan',
          name: 'Plano Auris',
          quantity: 1,
          unit_amount: 123456,
        },
      ],
    },
  },
  '/registration/preview': {
    preview: {
      lines: [{ name: 'Plano Auris', quantity: 1, amount: 130000 }],
      list_total: 130000,
      total: 130000,
      days_left: 10,
      late_notices: true,
    },
  },
  '/registration': { renewal: { id: 1 } },
};

const mountModal = async () => {
  const wrapper = mount(RegisterSubscriptionModal, {
    props: { registrationUrl: '/registration' },
  });
  await flushPromises();
  await wrapper.find('[data-test-id="registration-account"]').setValue(7);
  await flushPromises();
  return wrapper;
};

describe('RegisterSubscriptionModal', () => {
  beforeEach(() => {
    global.fetch = vi.fn(url =>
      Promise.resolve({ ok: true, json: async () => RESPONSES[url] })
    );
  });

  it('fills the form from the last Stripe subscription', async () => {
    const wrapper = await mountModal();

    expect(
      wrapper.find('[data-test-id="registration-due-on"]').element.value
    ).toBe('2027-01-30');
    expect(wrapper.text()).toContain('O Stripe ainda renova a assinatura');
  });

  it('shows the summary before registering', async () => {
    const wrapper = await mountModal();
    await wrapper.find('form').trigger('submit');
    await flushPromises();

    const summary = wrapper.find('[data-test-id="registration-summary"]');
    expect(summary.text()).toContain('30/01/2027');
    expect(
      wrapper.find('[data-test-id="registration-late-notices"]').exists()
    ).toBe(true);
    expect(wrapper.emitted('registered')).toBeUndefined();

    await wrapper
      .find('[data-test-id="registration-confirm"]')
      .trigger('click');
    await flushPromises();

    const [, options] = global.fetch.mock.calls.at(-1);
    expect(JSON.parse(options.body)).toMatchObject({
      account_id: 7,
      billing_cycle: 'semiannual',
      items: [{ kind: 'plan', quantity: 1, unit_amount: 123456 }],
      amount_override: null,
    });
    expect(wrapper.emitted('registered')).toHaveLength(1);
  });

  it('shows why a registration was refused', async () => {
    const wrapper = await mountModal();
    global.fetch = vi.fn(() =>
      Promise.resolve({
        ok: false,
        json: async () => ({
          error: 'O próximo vencimento precisa ser futuro',
        }),
      })
    );
    await wrapper.find('form').trigger('submit');
    await flushPromises();

    expect(
      wrapper.find('[data-test-id="registration-error"]').text()
    ).toContain('precisa ser futuro');
  });
});
