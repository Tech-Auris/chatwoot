import { mount } from '@vue/test-utils';
import Badge from '../Badge.vue';

describe('Badge', () => {
  it('renders the default brand pill', () => {
    const wrapper = mount(Badge, { props: { label: 'New' } });
    expect(wrapper.text()).toBe('New');
    expect(wrapper.classes()).toContain('rounded-full');
    expect(wrapper.classes()).toContain('bg-n-brand');
    expect(wrapper.classes()).toContain('text-n-primary-fg');
  });

  it('uses the tone over the variant', () => {
    const wrapper = mount(Badge, {
      props: { label: 'Ok', variant: 'outline', tone: 'success' },
    });
    expect(wrapper.classes()).toContain('bg-n-success/15');
    expect(wrapper.classes()).not.toContain('border-n-weak');
  });

  it('uses the status over the tone', () => {
    const wrapper = mount(Badge, {
      props: { label: 'Paused', tone: 'success', status: 'paused' },
    });
    expect(wrapper.classes()).toContain('bg-n-warning');
  });
});
