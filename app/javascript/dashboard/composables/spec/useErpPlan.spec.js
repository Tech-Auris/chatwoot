import { ref } from 'vue';
import { useErpPlan } from '../useErpPlan';
import { useAccount } from '../useAccount';

vi.mock('../useAccount');

const withAccount = account =>
  useAccount.mockReturnValue({ currentAccount: ref(account) });

describe('useErpPlan', () => {
  it('is Padrão when erp_enabled is on', () => {
    withAccount({ erp_enabled: true });
    const { isPadrao, isFree } = useErpPlan();
    expect(isPadrao.value).toBe(true);
    expect(isFree.value).toBe(false);
  });

  it('is Free otherwise', () => {
    withAccount({ erp_enabled: false });
    expect(useErpPlan().isFree.value).toBe(true);
  });

  it('has an external ERP only when the account has an erp_source_id', () => {
    withAccount({ erp_source_id: 2 });
    expect(useErpPlan().hasExternalErp.value).toBe(true);
    withAccount({ erp_source_id: null });
    expect(useErpPlan().hasExternalErp.value).toBe(false);
  });

  it('does not count Google Calendar (erp_source_id 1) as an external ERP', () => {
    withAccount({ erp_source_id: 1 });
    expect(useErpPlan().hasExternalErp.value).toBe(false);
  });
});
