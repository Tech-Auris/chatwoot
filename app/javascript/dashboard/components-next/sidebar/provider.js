import { inject, provide, ref, computed, watch } from 'vue';
import { usePolicy } from 'dashboard/composables/usePolicy';
import { useRoute, useRouter } from 'vue-router';
import { useUISettings } from 'dashboard/composables/useUISettings';

const SidebarControl = Symbol('SidebarControl');

// Shared state for active popover (only one can be open at a time)
const activePopover = ref(null);
let globalCloseTimeout = null;

// Dual menu like the Dashboard: an icon rail (labels optional) and an item
// panel for the selected group. Both choices persist in the UI settings.
export function useSidebarLayout() {
  const { uiSettings, updateUISettings } = useUISettings();

  const isPanelOpen = ref(uiSettings.value.sidebar_panel_open ?? true);
  const isRailExpanded = ref(uiSettings.value.sidebar_rail_expanded ?? false);

  const setPanelOpen = open => {
    isPanelOpen.value = open;
    updateUISettings({ sidebar_panel_open: open });
  };

  const togglePanel = () => setPanelOpen(!isPanelOpen.value);

  const toggleRail = () => {
    isRailExpanded.value = !isRailExpanded.value;
    updateUISettings({ sidebar_rail_expanded: isRailExpanded.value });
  };

  return {
    isPanelOpen,
    isRailExpanded,
    setPanelOpen,
    togglePanel,
    toggleRail,
  };
}

// Wide screens (routes with `meta.collapseSidebar`) close the item panel on
// entry without touching the saved preference, and open it again on exit —
// unless the user toggled it meanwhile, which then sticks.
export function useRouteSidebarCollapse({ route, isPanelOpen, isMobile }) {
  let openBefore = null;
  watch(
    () => !!route.meta?.collapseSidebar,
    collapse => {
      if (isMobile.value) return;
      if (collapse) {
        openBefore = isPanelOpen.value;
        isPanelOpen.value = false;
        return;
      }
      if (openBefore !== null && !isPanelOpen.value) {
        isPanelOpen.value = openBefore;
      }
      openBefore = null;
    },
    { immediate: true }
  );
}

// The child the current route points at. Our routes are not always nested
// correctly, so the active state is resolved here instead of RouterLink.
export function findActiveChild(children, route, resolvePath) {
  const navigable = children?.flatMap(child => child.children || child) || [];

  const pathSame = navigable.find(
    child => child.to && route.path === resolvePath(child.to)
  );
  if (pathSame) return pathSame;

  // activeOn ranks above a path prefix; among several, the one whose params
  // match the route wins (e.g. contact segments share the route name).
  const activeOnPages = navigable.filter(child =>
    child.activeOn?.includes(route.name)
  );
  if (activeOnPages.length > 0) {
    const rankedPage = activeOnPages.find(child =>
      Object.keys(child.to.params || {}).every(
        key => String(child.to.params[key]) === String(route.params[key])
      )
    );
    return rankedPage ?? activeOnPages[0];
  }

  return navigable.find(child => {
    if (!child.to) return false;
    const childPath = resolvePath(child.to);
    return route.path === childPath || route.path.startsWith(`${childPath}/`);
  });
}

// A top-level menu item is active when the route is its own link or one of
// its children.
export function isMenuItemActive(item, route, resolvePath) {
  if (item.children) {
    return !!findActiveChild(item.children, route, resolvePath);
  }
  if (!item.to) return false;
  return (
    route.path === resolvePath(item.to) ||
    (item.activeOn || []).includes(route.name)
  );
}

export function usePopoverState() {
  const setActivePopover = name => {
    clearTimeout(globalCloseTimeout);
    activePopover.value = name;
  };

  const closeActivePopover = () => {
    activePopover.value = null;
  };

  const scheduleClose = (delay = 150) => {
    clearTimeout(globalCloseTimeout);
    globalCloseTimeout = setTimeout(() => {
      closeActivePopover();
    }, delay);
  };

  const cancelClose = () => {
    clearTimeout(globalCloseTimeout);
  };

  return {
    activePopover,
    setActivePopover,
    closeActivePopover,
    scheduleClose,
    cancelClose,
  };
}

export function useSidebarContext() {
  const context = inject(SidebarControl, null);
  if (context === null) {
    throw new Error(`Component is missing a parent <Sidebar /> component.`);
  }

  const router = useRouter();
  const { shouldShow, checkFeatureAccess } = usePolicy();

  const resolvePath = to => {
    if (to) return router.resolve(to)?.path || '/';
    return '/';
  };

  // Helper to find route definition by name without resolving
  const findRouteByName = name => {
    const routes = router.getRoutes();
    return routes.find(route => route.name === name);
  };

  const resolvePermissions = to => {
    if (!to) return [];

    // If navigationPath param exists, get the target route definition
    if (to.params?.navigationPath) {
      const targetRoute = findRouteByName(to.params.navigationPath);
      return targetRoute?.meta?.permissions ?? [];
    }

    return router.resolve(to)?.meta?.permissions ?? [];
  };

  const resolveFeatureFlag = to => {
    if (!to) return '';

    // If navigationPath param exists, get the target route definition
    if (to.params?.navigationPath) {
      const targetRoute = findRouteByName(to.params.navigationPath);
      return targetRoute?.meta?.featureFlag || '';
    }

    return router.resolve(to)?.meta?.featureFlag || '';
  };

  const resolveFeatureAccess = to => {
    if (!to) return null;

    if (to.params?.navigationPath) {
      const targetRoute = findRouteByName(to.params.navigationPath);
      return targetRoute?.meta?.featureAccess || null;
    }

    return router.resolve(to)?.meta?.featureAccess || null;
  };

  const resolveInstallationType = to => {
    if (!to) return [];

    // If navigationPath param exists, get the target route definition
    if (to.params?.navigationPath) {
      const targetRoute = findRouteByName(to.params.navigationPath);
      return targetRoute?.meta?.installationTypes || [];
    }

    return router.resolve(to)?.meta?.installationTypes || [];
  };

  const isAllowed = to => {
    const permissions = resolvePermissions(to);
    const featureFlag = resolveFeatureFlag(to);
    const installationType = resolveInstallationType(to);

    return (
      checkFeatureAccess(resolveFeatureAccess(to)) &&
      shouldShow(featureFlag, permissions, installationType)
    );
  };

  return {
    ...context,
    resolvePath,
    resolvePermissions,
    resolveFeatureAccess,
    resolveFeatureFlag,
    isAllowed,
  };
}

export function provideSidebarContext(context) {
  provide(SidebarControl, context);
}

// Children of a menu group the user may open, the first one to land on and
// the one the route points at. Shared by the rail item and the item panel.
export function useSidebarGroupChildren(getChildren) {
  const route = useRoute();
  const { isAllowed, resolvePath } = useSidebarContext();

  const visibleChildren = computed(() =>
    (getChildren() || []).filter(child => {
      if (child.children) {
        return child.children.some(sub => sub.to && isAllowed(sub.to));
      }
      return child.to && isAllowed(child.to);
    })
  );

  const accessibleItems = computed(() =>
    visibleChildren.value
      .flatMap(child => child.children || child)
      .filter(child => child.to && isAllowed(child.to))
  );

  const activeChild = computed(() =>
    findActiveChild(getChildren(), route, resolvePath)
  );

  return { visibleChildren, accessibleItems, activeChild };
}
