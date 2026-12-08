import { mount } from '@vue/test-utils';
import CampaignRecurrenceSettings from '../CampaignRecurrenceSettings.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: (key, params) => (params ? `${key} ${JSON.stringify(params)}` : key),
    locale: { value: 'pt_BR' },
  }),
}));

const mountSettings = props =>
  mount(CampaignRecurrenceSettings, {
    props,
    global: {
      stubs: { RecurrenceDropdown: true, RecurrenceCustomModal: true },
    },
  });

describe('Campaign recurrence settings', () => {
  it('sums up the rule with the next dates', () => {
    const wrapper = mountSettings({
      rule: {
        frequency: 'weekly',
        interval: 1,
        week_days: [1],
        end_type: 'never',
      },
      firstSend: new Date(2026, 10, 23, 9, 0),
    });

    const summary = wrapper.text();
    expect(summary).toContain('CAMPAIGN.WHATSAPP.RECURRENCE.SUMMARY');
    expect(summary).toContain('"time":"09:00"');
    expect(summary).toContain('"dates":"23/11, 30/11, 07/12"');
  });

  it('shows no summary before the first send is picked', () => {
    const wrapper = mountSettings({
      rule: { frequency: 'daily', interval: 1, end_type: 'never' },
      firstSend: null,
    });

    expect(wrapper.text()).not.toContain('SUMMARY');
  });
});
