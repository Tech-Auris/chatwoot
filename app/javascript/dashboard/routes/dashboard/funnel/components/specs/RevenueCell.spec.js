import { mount } from '@vue/test-utils';
import RevenueCell from '../RevenueCell.vue';

const mountCell = props => mount(RevenueCell, { props });

describe('RevenueCell', () => {
  it('shows the amount without the badge when every attendance was paid', () => {
    const wrapper = mountCell({ cents: 1500000, estimatedCount: 0 });

    expect(wrapper.text()).toContain('15.000,00');
    expect(wrapper.find('span span').exists()).toBe(false);
  });

  it('marks the attendances valued without a payment', () => {
    const wrapper = mountCell({ cents: 40000, estimatedCount: 2 });

    expect(wrapper.find('span span').exists()).toBe(true);
  });
});
