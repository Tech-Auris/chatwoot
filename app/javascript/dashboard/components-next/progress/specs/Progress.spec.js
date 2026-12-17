import { mount } from '@vue/test-utils';
import Progress from '../Progress.vue';

describe('Progress', () => {
  it('clamps the value and paints the tone', () => {
    const wrapper = mount(Progress, { props: { value: 140, tone: 'warning' } });
    const bar = wrapper.find('[role="progressbar"]');
    expect(bar.attributes('aria-valuenow')).toBe('100');
    const fill = bar.find('div');
    expect(fill.classes()).toContain('bg-n-warning');
    expect(fill.attributes('style')).toContain('width: 100%');
  });
});
