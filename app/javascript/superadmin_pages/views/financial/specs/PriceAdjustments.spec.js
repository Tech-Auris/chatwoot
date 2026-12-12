import { mount, flushPromises } from '@vue/test-utils';
import PriceAdjustments from '../PriceAdjustments.vue';

const componentData = {
  configured: true,
  data_url: '/data.json',
  preview_url: '/preview.json',
  create_url: '/create.json',
  cancel_url: '/price_adjustments',
};

const DATA = {
  products: [
    {
      id: 'prod_plan',
      name: 'Plano Auris',
      unit_amount: 50000,
      currency: 'brl',
    },
  ],
  earliest_effective_on: '2027-01-06',
  notice_days: 30,
  history: [],
};

const PREVIEW = {
  unlinked_count: 0,
  rows: [
    {
      account_id: 1,
      account_name: 'Sorriso Vivo',
      stripe_subscription_id: 'sub_1',
      stripe_subscription_item_id: 'si_1',
      quantity: 1,
      old_amount: 45000,
      new_amount: 49500,
      state: 'ok',
      manual: false,
    },
    {
      account_id: 2,
      account_name: 'Odonto Prime',
      stripe_subscription_id: 'sub_2',
      stripe_subscription_item_id: 'si_2',
      quantity: 1,
      old_amount: 38000,
      new_amount: 41800,
      state: 'review',
      manual: true,
      lines: [
        {
          stripe_subscription_item_id: 'si_2',
          name: 'Auris completo',
          quantity: 1,
          old_amount: 38000,
          new_amount: 41800,
        },
      ],
    },
  ],
};

const respond = body =>
  Promise.resolve({ ok: true, json: () => Promise.resolve(body) });

describe('PriceAdjustments', () => {
  let fetchMock;

  beforeEach(() => {
    fetchMock = vi.fn(url => {
      if (url === '/data.json') return respond(DATA);
      if (url === '/preview.json') return respond(PREVIEW);
      return respond({ adjustment: {} });
    });
    vi.stubGlobal('fetch', fetchMock);
    vi.stubGlobal('confirm', () => true);
  });

  afterEach(() => vi.unstubAllGlobals());

  const setUp = async () => {
    const wrapper = mount(PriceAdjustments, { props: { componentData } });
    await flushPromises();
    await wrapper.find('input[placeholder="550,00"]').setValue('550,00');
    await wrapper.find('input[type="date"]').setValue('2027-02-01');
    await wrapper
      .findAll('button')
      .find(b => b.text() === 'Ver prévia')
      .trigger('click');
    await flushPromises();
    return wrapper;
  };

  const scheduleButton = wrapper =>
    wrapper.findAll('button').find(b => b.text() === 'Programar reajuste');

  it('shows each customer before and after, with the percent of the raise', async () => {
    const wrapper = await setUp();

    expect(wrapper.text()).toContain('+10,0%');
    expect(wrapper.text()).toContain('Sorriso Vivo');
    expect(wrapper.text()).toContain('10%');
    expect(wrapper.text()).toMatch(/R\$\s495,00/);
    expect(wrapper.text()).toContain('revisar');
  });

  it('holds the schedule button until every review row has a value', async () => {
    const wrapper = await setUp();
    expect(scheduleButton(wrapper).attributes('disabled')).toBeUndefined();

    await wrapper.find('tbody input:not([type="checkbox"])').setValue('');
    expect(scheduleButton(wrapper).attributes('disabled')).toBeDefined();

    // Leaving the customer out of the raise also releases it.
    await wrapper.findAll('input[type="checkbox"]')[1].setValue(true);
    expect(scheduleButton(wrapper).attributes('disabled')).toBeUndefined();
  });

  it('sends the reviewed value and the exclusions', async () => {
    const wrapper = await setUp();
    await wrapper.find('tbody input:not([type="checkbox"])').setValue('420,00');

    await scheduleButton(wrapper).trigger('click');
    await flushPromises();

    const [, request] = fetchMock.mock.calls.find(
      ([url]) => url === '/create.json'
    );
    expect(JSON.parse(request.body)).toMatchObject({
      stripe_product_id: 'prod_plan',
      old_unit_amount: 50000,
      new_unit_amount: 55000,
      effective_on: '2027-02-01',
      overrides: {
        sub_2: { new_amount: 42000, stripe_subscription_item_id: 'si_2' },
      },
    });
  });
});
