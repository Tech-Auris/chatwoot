import { mount } from '@vue/test-utils';
import EmptyState from '../EmptyState.vue';

describe('EmptyState', () => {
  it('renders title, description and action', () => {
    const wrapper = mount(EmptyState, {
      props: { title: 'No contacts', description: 'Import a list' },
      slots: { action: '<button>Import</button>' },
    });
    expect(wrapper.find('h3').text()).toBe('No contacts');
    expect(wrapper.text()).toContain('Import a list');
    expect(wrapper.find('button').text()).toBe('Import');
  });
});
