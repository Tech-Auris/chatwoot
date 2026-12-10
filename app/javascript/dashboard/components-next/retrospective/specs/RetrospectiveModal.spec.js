import { mount } from '@vue/test-utils';
import { h } from 'vue';
import RetrospectiveModal from '../RetrospectiveModal.vue';

const close = vi.fn();
const retrospective = {
  value: {
    account_name: 'Clínica Sorriso Pleno',
    from: '2026-01-01T00:00:00-03:00',
    to: '2026-12-14T23:59:59-03:00',
    slides: [
      { key: 'ai_conversations', value: 4812, chip: { messages: 9360 } },
      { key: 'hours_saved', value: 312, days: 39 },
      {
        key: 'appointments',
        value: 1096,
        chip: { month: '2026-10', count: 148 },
      },
    ],
  },
};

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
    locale: { value: 'pt_BR' },
  }),
  I18nT: {
    props: ['keypath'],
    setup:
      (props, { slots }) =>
      () =>
        h('p', [props.keypath, slots.verb?.(), slots.year?.()]),
  },
}));
vi.mock('dashboard/composables/useKeyboardEvents', () => ({
  useKeyboardEvents: vi.fn(),
}));
vi.mock('../useRetrospective', () => ({
  RETROSPECTIVE_YEAR: 2026,
  useRetrospective: () => ({ retrospective, close }),
}));

const mountModal = () =>
  mount(RetrospectiveModal, { global: { stubs: { teleport: true } } });

const button = (wrapper, label) =>
  wrapper.findAll('button').find(b => b.text().includes(label));

describe('RetrospectiveModal', () => {
  it('shows the first KPI with its chip, the counter and the data range', () => {
    const wrapper = mountModal();

    expect(wrapper.text()).toContain(
      'RETROSPECTIVE.COUNTER {"current":1,"total":3}'
    );
    expect(wrapper.text()).toContain('4.812');
    expect(wrapper.text()).toContain('{"count":"9.360"}');
    expect(wrapper.text()).toContain(
      'RETROSPECTIVE.DATA_RANGE {"from":"01/01","to":"14/12/2026"}'
    );
    expect(wrapper.find('em').text()).toBe(
      'RETROSPECTIVE.SLIDES.AI_CONVERSATIONS.VERB'
    );
  });

  it('goes forward and back, showing the data range only on the first slide', async () => {
    const wrapper = mountModal();

    await button(wrapper, 'RETROSPECTIVE.NEXT').trigger('click');
    expect(wrapper.text()).toContain('{"current":2,"total":3}');
    expect(wrapper.text()).toContain('{"days":"39"}');
    expect(wrapper.text()).not.toContain('RETROSPECTIVE.DATA_RANGE');

    await button(wrapper, 'RETROSPECTIVE.NEXT').trigger('click');
    expect(wrapper.text()).toContain('{"month":"Outubro","count":"148"}');

    await button(wrapper, 'RETROSPECTIVE.BACK').trigger('click');
    expect(wrapper.text()).toContain('{"current":2,"total":3}');
  });

  it('ends with Happy New Year, replay and close', async () => {
    const wrapper = mountModal();
    for (let i = 0; i < 3; i += 1) {
      // eslint-disable-next-line no-await-in-loop
      await button(wrapper, 'RETROSPECTIVE.NEXT').trigger('click');
    }

    expect(wrapper.text()).toContain('RETROSPECTIVE.FINAL.TITLE');
    expect(wrapper.text()).not.toContain('RETROSPECTIVE.COUNTER');

    await button(wrapper, 'RETROSPECTIVE.FINAL.CLOSE').trigger('click');
    expect(close).toHaveBeenCalled();

    await button(wrapper, 'RETROSPECTIVE.FINAL.REPLAY').trigger('click');
    expect(wrapper.text()).toContain('{"current":1,"total":3}');
  });
});
