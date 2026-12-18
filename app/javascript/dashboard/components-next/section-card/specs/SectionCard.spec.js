import { mount } from '@vue/test-utils';
import SectionCard from '../SectionCard.vue';

describe('SectionCard', () => {
  it('renders the glass card with title, description and content', () => {
    const wrapper = mount(SectionCard, {
      props: { title: 'Hours', description: 'When the clinic opens' },
      slots: { default: '<p>body</p>', actions: '<button>Edit</button>' },
    });
    expect(wrapper.classes()).toContain('rounded-card');
    expect(wrapper.classes()).toContain('shadow-glass');
    expect(wrapper.find('h2').text()).toBe('Hours');
    expect(wrapper.text()).toContain('When the clinic opens');
    expect(wrapper.text()).toContain('body');
    expect(wrapper.text()).toContain('Edit');
  });

  it('paints the destructive tone', () => {
    const wrapper = mount(SectionCard, {
      props: { title: 'Danger zone', tone: 'destructive' },
    });
    expect(wrapper.classes()).toContain('border-n-destructive/30');
    expect(wrapper.find('h2').classes()).toContain('text-n-destructive');
  });

  it('drops the card chrome when nested', () => {
    const wrapper = mount(SectionCard, {
      props: { title: 'Inner', nested: true },
    });
    expect(wrapper.classes()).not.toContain('rounded-card');
  });
});
