import { mount } from '@vue/test-utils';
import PageHeader from '../PageHeader.vue';

describe('PageHeader', () => {
  it('renders title, description and the right-side slots', () => {
    const wrapper = mount(PageHeader, {
      props: { title: 'Agents', description: 'Who answers' },
      slots: {
        actions: '<button>Add</button>',
        status: '<span>On</span>',
      },
    });
    expect(wrapper.find('h1').text()).toBe('Agents');
    expect(wrapper.find('p').text()).toBe('Who answers');
    expect(wrapper.text()).toContain('Add');
    expect(wrapper.text()).toContain('On');
  });

  it('skips the description and actions when not given', () => {
    const wrapper = mount(PageHeader, { props: { title: 'Agents' } });
    expect(wrapper.find('p').exists()).toBe(false);
    expect(wrapper.find('.shrink-0').exists()).toBe(false);
  });
});
