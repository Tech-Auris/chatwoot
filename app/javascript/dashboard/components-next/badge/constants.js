// Dashboard state colours (lib/tom.ts and lib/statusConfig.ts) in one place.
// Screens pick a tone or a status instead of writing colour chains.
export const TONES = ['success', 'warning', 'destructive', 'info', 'muted'];

// Soft pill: light fill + text + border.
export const TONE_BADGE_CLASSES = {
  success: 'bg-n-success/15 text-n-success border-n-success/20',
  warning: 'bg-n-warning/15 text-n-warning border-n-warning/20',
  destructive: 'bg-n-destructive/15 text-n-destructive border-n-destructive/20',
  info: 'bg-n-brand/15 text-n-brand border-n-brand/20',
  muted: 'bg-n-slate-2 text-n-slate-11 border-transparent',
};

// Solid fill (progress bars, dots).
export const TONE_FILL_CLASSES = {
  success: 'bg-n-success',
  warning: 'bg-n-warning',
  destructive: 'bg-n-destructive',
  info: 'bg-n-brand',
  muted: 'bg-n-slate-11/40',
};

export const STATUSES = ['active', 'paused', 'off', 'inactive', 'archived'];

export const STATUS_BADGE_CLASSES = {
  active: 'bg-n-success text-white border-transparent',
  paused: 'bg-n-warning text-white border-transparent',
  off: 'bg-n-destructive text-white border-transparent',
  inactive: 'bg-n-slate-3 text-n-slate-12 border-transparent',
  archived: 'bg-n-slate-2 text-n-slate-11 border-transparent',
};

export const VARIANT_BADGE_CLASSES = {
  default: 'bg-n-brand text-n-primary-fg border-transparent',
  secondary: 'bg-n-slate-3 text-n-slate-12 border-transparent',
  destructive: 'bg-n-destructive text-white border-transparent',
  outline: 'text-n-slate-12 border-n-weak',
};
