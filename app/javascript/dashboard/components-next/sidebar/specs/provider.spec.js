import { nextTick, reactive, ref } from 'vue';
import { useRouteSidebarCollapse } from '../provider';

const setup = ({ width = 200, mobile = false, collapse = false } = {}) => {
  const route = reactive({ meta: { collapseSidebar: collapse } });
  const sidebarWidth = ref(width);
  useRouteSidebarCollapse({ route, sidebarWidth, isMobile: ref(mobile) });
  const visit = async collapseSidebar => {
    route.meta = { collapseSidebar };
    await nextTick();
  };
  return { sidebarWidth, visit };
};

describe('useRouteSidebarCollapse', () => {
  it('collapses on a wide route and restores the width on leaving', async () => {
    const { sidebarWidth, visit } = setup({ width: 240 });

    await visit(true);
    expect(sidebarWidth.value).toBe(56);

    await visit(false);
    expect(sidebarWidth.value).toBe(240);
  });

  it('collapses when the app opens straight on the wide route', () => {
    const { sidebarWidth } = setup({ width: 240, collapse: true });

    expect(sidebarWidth.value).toBe(56);
  });

  it('keeps the sidebar the user opened while on the wide route', async () => {
    const { sidebarWidth, visit } = setup({ width: 240 });

    await visit(true);
    sidebarWidth.value = 200;
    await visit(false);
    expect(sidebarWidth.value).toBe(200);

    await visit(true);
    expect(sidebarWidth.value).toBe(56);
  });

  it('does nothing on mobile', async () => {
    const { sidebarWidth, visit } = setup({ width: 240, mobile: true });

    await visit(true);
    expect(sidebarWidth.value).toBe(240);
  });
});
