import { mount, flushPromises } from '@vue/test-utils';
import Subscriptions from '../Subscriptions.vue';

const delinquency = {
  stage: 'warning',
  ai_off_on: '2026-12-18',
  suspension_on: '2026-12-25',
  invoice_url: 'https://invoice.stripe.com/in_1',
  amount: 59900,
  currency: 'brl',
  collection_method: 'send_invoice',
  overdue_since: 1765800000,
};

const mountWith = async (overrides, ladderEnabled = true) => {
  global.fetch = vi.fn(() =>
    Promise.resolve({
      ok: true,
      json: async () => ({
        accounts: [
          {
            id: 1,
            name: 'Clínica Antiga',
            stripe_customer_id: 'cus_1',
            subscriptions: [],
            delinquency: overrides && { ...delinquency, ...overrides },
          },
        ],
        meta: {
          total_pages: 1,
          overdue_count: 4,
          legacy_monthly_ladder_enabled: ladderEnabled,
        },
      }),
    })
  );
  const wrapper = mount(Subscriptions, {
    props: { componentData: { configured: true, data_url: '/data' } },
  });
  await flushPromises();
  return wrapper;
};

const column = wrapper => wrapper.find('[data-test-id="delinquency"]').text();

describe('Subscriptions — Inadimplência', () => {
  it('shows the step, how the customer pays and what comes next', async () => {
    const wrapper = await mountWith({});

    expect(column(wrapper)).toContain('Em aviso');
    expect(column(wrapper)).toContain('Fatura');
    expect(column(wrapper)).toContain(
      'IA desliga em 18/12/2026 · Suspende em 25/12/2026'
    );
  });

  it('keeps the column empty for who is up to date', async () => {
    expect(column(await mountWith(null))).toBe('—');
  });

  it('explains who would enter while the key is off', async () => {
    const wrapper = await mountWith({ stage: 'outside' }, false);
    const tab = wrapper
      .findAll('button')
      .find(button => button.text().includes('Em atraso'));
    expect(tab.text()).toContain('4');
    await tab.trigger('click');
    await flushPromises();

    expect(global.fetch.mock.calls.at(-1)[0]).toContain('scope=overdue');
    expect(wrapper.find('[data-test-id="ladder-off"]').exists()).toBe(true);
    expect(column(wrapper)).toContain(
      'Entra na régua quando a chave for ligada'
    );
  });
});
