import { mount } from '@vue/test-utils';
import StatTiles from '../StatTiles.vue';

const tiles = [
  { id: 'open', label: 'Open', value: 12, icon: 'i-lucide-inbox' },
  {
    id: 'late',
    label: 'Late',
    value: 3,
    icon: 'i-lucide-clock',
    tone: 'warning',
    hint: 'Over 24h',
    clickable: true,
    active: true,
  },
];

describe('StatTiles', () => {
  it('renders a tile per entry with value, label and hint', () => {
    const wrapper = mount(StatTiles, { props: { tiles, cols: 4 } });
    expect(wrapper.classes()).toContain('xl:grid-cols-4');
    expect(wrapper.text()).toContain('12');
    expect(wrapper.text()).toContain('Open');
    expect(wrapper.text()).toContain('Over 24h');
  });

  it('makes clickable tiles buttons that emit select', async () => {
    const wrapper = mount(StatTiles, { props: { tiles } });
    const buttons = wrapper.findAll('button');
    expect(buttons).toHaveLength(1);
    expect(buttons[0].attributes('aria-pressed')).toBe('true');
    expect(buttons[0].classes()).toContain('ring-n-brand');
    await buttons[0].trigger('click');
    expect(wrapper.emitted('select')[0][0].id).toBe('late');
  });
});
