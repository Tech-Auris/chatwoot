import { mount } from '@vue/test-utils';
import StatusToggleBadge from '../StatusToggleBadge.vue';

describe('StatusToggleBadge', () => {
  it('shows the active vinculo pill', () => {
    const wrapper = mount(StatusToggleBadge, { props: { modelValue: true } });
    expect(wrapper.text()).toBe('Active');
    expect(wrapper.classes()).toContain('bg-n-vinculo');
    expect(wrapper.attributes('aria-pressed')).toBe('true');
  });

  it('uses the inactive status colour and label, and toggles', async () => {
    const wrapper = mount(StatusToggleBadge, {
      props: { modelValue: false, inactiveStatus: 'paused' },
    });
    expect(wrapper.text()).toBe('Paused');
    expect(wrapper.classes()).toContain('bg-n-warning');
    await wrapper.trigger('click');
    expect(wrapper.emitted('update:modelValue')[0]).toEqual([true]);
    expect(wrapper.emitted('toggle')[0]).toEqual([true]);
  });

  it('does nothing when disabled', async () => {
    const wrapper = mount(StatusToggleBadge, { props: { disabled: true } });
    await wrapper.trigger('click');
    expect(wrapper.emitted('toggle')).toBeUndefined();
  });
});
