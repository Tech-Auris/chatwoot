import { nextTick, reactive, ref } from 'vue';
import {
  useRouteSidebarCollapse,
  findActiveChild,
  isMenuItemActive,
} from '../provider';

const setup = ({ open = true, mobile = false, collapse = false } = {}) => {
  const route = reactive({ meta: { collapseSidebar: collapse } });
  const isPanelOpen = ref(open);
  useRouteSidebarCollapse({ route, isPanelOpen, isMobile: ref(mobile) });
  const visit = async collapseSidebar => {
    route.meta = { collapseSidebar };
    await nextTick();
  };
  return { isPanelOpen, visit };
};

describe('useRouteSidebarCollapse', () => {
  it('closes the panel on a wide route and opens it again on leaving', async () => {
    const { isPanelOpen, visit } = setup();

    await visit(true);
    expect(isPanelOpen.value).toBe(false);

    await visit(false);
    expect(isPanelOpen.value).toBe(true);
  });

  it('closes the panel when the app opens straight on the wide route', () => {
    const { isPanelOpen } = setup({ collapse: true });

    expect(isPanelOpen.value).toBe(false);
  });

  it('keeps a closed panel closed after leaving the wide route', async () => {
    const { isPanelOpen, visit } = setup({ open: false });

    await visit(true);
    await visit(false);
    expect(isPanelOpen.value).toBe(false);
  });

  it('keeps the panel the user opened while on the wide route', async () => {
    const { isPanelOpen, visit } = setup({ open: false });

    await visit(true);
    isPanelOpen.value = true;
    await visit(false);
    expect(isPanelOpen.value).toBe(true);
  });

  it('does nothing on mobile', async () => {
    const { isPanelOpen, visit } = setup({ mobile: true });

    await visit(true);
    expect(isPanelOpen.value).toBe(true);
  });
});

const resolvePath = to => `/${to.name}`;
const route = (path, name = '', params = {}) => ({ path, name, params });

const conversations = {
  name: 'Conversation',
  children: [
    { name: 'All', to: { name: 'home' }, activeOn: ['inbox_conversation'] },
    {
      name: 'Teams',
      children: [
        {
          name: 'Team 1',
          to: { name: 'team', params: { teamId: 1 } },
          activeOn: ['team_conversations'],
        },
        {
          name: 'Team 2',
          to: { name: 'team', params: { teamId: 2 } },
          activeOn: ['team_conversations'],
        },
      ],
    },
  ],
};

describe('findActiveChild', () => {
  it('matches the child whose path is the route path', () => {
    expect(
      findActiveChild(conversations.children, route('/home'), resolvePath).name
    ).toBe('All');
  });

  it('ranks activeOn children by the route params', () => {
    const active = findActiveChild(
      conversations.children,
      route('/x', 'team_conversations', { teamId: '2' }),
      resolvePath
    );
    expect(active.name).toBe('Team 2');
  });

  it('falls back to a path prefix', () => {
    expect(
      findActiveChild(
        conversations.children,
        route('/home/conversations/9'),
        resolvePath
      ).name
    ).toBe('All');
  });

  it('returns nothing outside the group', () => {
    expect(
      findActiveChild(conversations.children, route('/contacts'), resolvePath)
    ).toBeUndefined();
  });
});

describe('isMenuItemActive', () => {
  it('marks a group active through its children', () => {
    expect(
      isMenuItemActive(
        conversations,
        route('/x', 'inbox_conversation'),
        resolvePath
      )
    ).toBe(true);
  });

  it('marks a direct link active by path or activeOn', () => {
    const funnel = { name: 'Funnel', to: { name: 'funnel' }, activeOn: [] };
    const home = {
      name: 'Home',
      to: { name: 'home_overview' },
      activeOn: ['home_overview_alias'],
    };

    expect(isMenuItemActive(funnel, route('/funnel'), resolvePath)).toBe(true);
    expect(
      isMenuItemActive(home, route('/y', 'home_overview_alias'), resolvePath)
    ).toBe(true);
    expect(isMenuItemActive(funnel, route('/home'), resolvePath)).toBe(false);
  });
});
