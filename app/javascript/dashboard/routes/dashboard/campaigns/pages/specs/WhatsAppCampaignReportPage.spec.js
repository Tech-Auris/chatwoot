import { shallowMount, flushPromises } from '@vue/test-utils';
import { computed, reactive } from 'vue';
import CampaignsAPI from 'dashboard/api/campaigns';
import WhatsAppCampaignReportPage from '../WhatsAppCampaignReportPage.vue';

const route = reactive({ params: { accountId: '1', campaignId: '7' } });

vi.mock('vue-router', () => ({
  useRoute: () => route,
  useRouter: () => ({ push: vi.fn() }),
}));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/composables/store', () => ({
  useMapGetter: () => computed(() => 1),
}));
vi.mock('dashboard/api/campaigns', () => ({
  default: { report: vi.fn(() => Promise.resolve({ data: {} })) },
}));

describe('WhatsAppCampaignReportPage', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    CampaignsAPI.report.mockClear();
    route.params = { accountId: '1', campaignId: '7' };
  });

  afterEach(() => vi.useRealTimers());

  it('does not request a report when the route loses the campaign id', async () => {
    shallowMount(WhatsAppCampaignReportPage);
    await flushPromises();
    expect(CampaignsAPI.report).toHaveBeenCalledTimes(1);
    expect(CampaignsAPI.report).toHaveBeenLastCalledWith(
      '7',
      expect.anything()
    );

    // Leaving the page: the route changes before the component unmounts.
    route.params = { accountId: '1' };
    await flushPromises();
    vi.advanceTimersByTime(500);
    await flushPromises();

    expect(CampaignsAPI.report).toHaveBeenCalledTimes(1);
  });
});
