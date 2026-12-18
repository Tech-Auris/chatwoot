import { mount } from '@vue/test-utils';
import VinculoTags from '../VinculoTags.vue';

const items = [
  { id: 'a', label: 'Unimed' },
  { id: 'b', label: 'Bradesco' },
  { id: 'c', label: 'Amil' },
];

describe('VinculoTags', () => {
  it('paints each chip by its status and emits toggle', async () => {
    const wrapper = mount(VinculoTags, {
      props: { items, statuses: { a: 'linked_active', b: 'linked_inactive' } },
    });
    const chips = wrapper.findAll('button');
    expect(chips[0].classes()).toContain('bg-n-vinculo');
    expect(chips[1].classes()).toContain('bg-n-warning/10');
    expect(chips[2].classes()).toContain('bg-n-slate-2');
    expect(chips[2].attributes('aria-pressed')).toBe('false');
    await chips[2].trigger('click');
    expect(wrapper.emitted('toggle')[0]).toEqual(['c']);
  });

  it('uses the negative tone for unlinked and disables busy chips', () => {
    const wrapper = mount(VinculoTags, {
      props: { items, negativeWhenUnlinked: true, busyIds: ['a'] },
    });
    const chips = wrapper.findAll('button');
    expect(chips[0].classes()).toContain('bg-n-destructive/10');
    expect(chips[0].attributes('disabled')).toBeDefined();
    expect(chips[0].attributes('aria-label')).toContain('Saving...');
  });

  it('shows the empty text', () => {
    const wrapper = mount(VinculoTags, { props: { items: [] } });
    expect(wrapper.text()).toBe('Nothing available.');
  });
});
