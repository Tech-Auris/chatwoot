import { mount } from '@vue/test-utils';
import StickyFooter from '../StickyFooter.vue';

describe('StickyFooter', () => {
  it('keeps Save disabled while the form is pristine', () => {
    const wrapper = mount(StickyFooter);
    expect(wrapper.find('button').attributes('disabled')).toBeDefined();
    expect(wrapper.text()).not.toContain('Unsaved changes');
  });

  it('enables Save when dirty and emits save', async () => {
    const wrapper = mount(StickyFooter, {
      props: { isDirty: true },
      slots: { meta: '<span>Last change: today</span>' },
    });
    expect(wrapper.text()).toContain('Unsaved changes');
    expect(wrapper.text()).toContain('Last change: today');
    await wrapper.find('button').trigger('click');
    expect(wrapper.emitted('save')).toHaveLength(1);
  });

  it('enables Save on a new record and shows saving', () => {
    const wrapper = mount(StickyFooter, {
      props: { alwaysEnabled: true, isSaving: true },
    });
    expect(wrapper.find('button').attributes('disabled')).toBeDefined();
    expect(wrapper.text()).toContain('Saving...');
  });
});
