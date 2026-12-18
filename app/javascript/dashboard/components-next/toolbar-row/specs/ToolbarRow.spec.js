import { mount } from '@vue/test-utils';
import ToolbarRow from '../ToolbarRow.vue';

describe('ToolbarRow', () => {
  it('hides the search when v-model:search is not bound', () => {
    const wrapper = mount(ToolbarRow, {
      slots: { actions: '<button>New</button>' },
    });
    expect(wrapper.find('input').exists()).toBe(false);
    expect(wrapper.text()).toContain('New');
  });

  it('shows the search and emits the typed value', async () => {
    const wrapper = mount(ToolbarRow, {
      props: { search: '', 'onUpdate:search': () => {} },
    });
    const input = wrapper.find('input');
    expect(input.attributes('placeholder')).toBe('Search...');
    await input.setValue('ana');
    expect(wrapper.emitted('update:search')[0]).toEqual(['ana']);
  });
});
