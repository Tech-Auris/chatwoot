import { mount } from '@vue/test-utils';
import ListPagination from '../ListPagination.vue';

describe('ListPagination', () => {
  it('stays hidden with a single page', () => {
    const wrapper = mount(ListPagination, { props: { totalItems: 20 } });
    expect(wrapper.find('nav').exists()).toBe(false);
  });

  it('shows the range and moves pages', async () => {
    const wrapper = mount(ListPagination, {
      props: { totalItems: 120, page: 2, 'onUpdate:page': () => {} },
    });
    expect(wrapper.text()).toContain('51–100 of 120 items');
    expect(wrapper.text()).toContain('Page 2 of 3');
    const [previous, next] = wrapper.findAll('button');
    await next.trigger('click');
    expect(wrapper.emitted('update:page')[0]).toEqual([3]);
    await previous.trigger('click');
    expect(wrapper.emitted('update:page')[1]).toEqual([1]);
  });
});
