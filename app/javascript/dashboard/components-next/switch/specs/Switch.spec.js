import { mount } from '@vue/test-utils';
import Switch from '../Switch.vue';

describe('Switch', () => {
  it('keeps the dense size by default', () => {
    const wrapper = mount(Switch);
    expect(wrapper.classes()).toContain('h-4');
    expect(wrapper.classes()).toContain('w-7');
  });

  it('renders the Dashboard form size and toggles', async () => {
    const wrapper = mount(Switch, { props: { size: 'md', modelValue: false } });
    expect(wrapper.classes()).toContain('h-6');
    expect(wrapper.classes()).toContain('w-11');
    await wrapper.trigger('click');
    expect(wrapper.emitted('update:modelValue')[0]).toEqual([true]);
  });
});
