export const VINCULO_STATUS = {
  UNLINKED: 'unlinked',
  LINKED_ACTIVE: 'linked_active',
  LINKED_INACTIVE: 'linked_inactive',
};

// Next state on click (cycle).
export const NEXT_VINCULO_STATUS = {
  unlinked: 'linked_active',
  linked_active: 'linked_inactive',
  linked_inactive: 'unlinked',
};

export const VINCULO_CLASSES = {
  unlinked: 'bg-n-slate-2 text-n-slate-11 border-n-weak hover:bg-n-slate-2/80',
  linked_active:
    'bg-n-vinculo text-n-vinculo-fg border-n-vinculo hover:bg-n-vinculo/90',
  linked_inactive:
    'bg-n-warning/10 text-n-warning border-n-warning/30 hover:bg-n-warning/15',
  negative:
    'bg-n-destructive/10 text-n-destructive border-n-destructive/30 hover:bg-n-destructive/15',
};

export const VINCULO_ICONS = {
  unlinked: 'i-lucide-x',
  linked_active: 'i-lucide-check',
  linked_inactive: 'i-lucide-alert-circle',
};
