// Auris visual identity guide v1.3, only for the Retrospectiva modal (kept
// apart from the app colors). Black #05070C, deep blue #16243E, deep +1
// #22385C, brand blue #3E72C4, soft #6E9AD6, light #BFD4EF, light core
// #F1F7FF. Blue only shows up inside the glow, which always stays at the
// bottom, away from the text.
export const GLOWS = {
  silk: 'absolute inset-0 bg-[radial-gradient(130%_90%_at_100%_100%,#F1F7FF_0%,#BFD4EF_10%,#6E9AD6_20%,#3E72C4_32%,#16243E_55%,#05070C_80%)]',
  aurora:
    'absolute -left-1/3 -bottom-1/3 w-[130%] h-3/4 -rotate-[16deg] blur-3xl bg-[radial-gradient(46%_60%_at_34%_60%,#F1F7FF_0%,#BFD4EF_20%,#3E72C4_40%,#22385C_56%,transparent_74%)]',
  core: 'absolute left-1/2 -bottom-1/4 -translate-x-1/2 size-[90%] rounded-full blur-2xl bg-[radial-gradient(circle,#FFFFFF_0%,#BFD4EF_24%,#3E72C4_46%,#16243E_62%,transparent_76%)]',
  horizon:
    'absolute inset-0 bg-[linear-gradient(180deg,#05070C_0%,#05070C_40%,#16243E_58%,#3E72C4_76%,#9FBCE0_90%,#F1F7FF_100%)]',
};

// One glow "beat" per KPI slide, alternating; the final slide uses horizon.
export const KPI_GLOWS = ['silk', 'aurora', 'core'];

export const CARD =
  'relative isolate flex flex-col overflow-hidden bg-[#05070C] rounded-[22px] w-[min(26rem,94vw)] h-[min(46rem,94vh)] p-7 shadow-[0_24px_60px_rgba(5,7,12,.5),0_6px_16px_rgba(5,7,12,.35)]';
export const GRAIN =
  "pointer-events-none absolute inset-0 bg-[url('/retrospective/grain.svg')] opacity-[0.09] mix-blend-overlay";

export const FONT_DISPLAY = "font-['Red_Hat_Display',sans-serif]";
export const FONT_TEXT = "font-['Red_Hat_Text',sans-serif]";
export const FONT_MONO = "font-['Red_Hat_Mono',monospace]";

export const VERB = `${FONT_DISPLAY} italic font-medium text-[#BFD4EF]`;
export const GLASS =
  'flex items-center gap-3 rounded-2xl border border-white/15 bg-white/[0.06] px-4 py-3 backdrop-blur-xl';
export const GLASS_NODE =
  'size-3 shrink-0 rounded-full bg-white shadow-[0_0_12px_4px_rgba(191,212,239,0.8)]';
export const BUTTON_PRIMARY = `${FONT_DISPLAY} h-12 rounded-full bg-white px-6 text-base font-bold text-[#05070C]`;
export const BUTTON_GLASS = `${FONT_DISPLAY} h-12 rounded-full border border-white/15 bg-white/[0.08] px-6 text-base font-bold text-white backdrop-blur-xl`;
export const BUTTON_DARK = `${FONT_DISPLAY} h-12 rounded-full bg-[#05070C] px-6 text-base font-bold text-white`;
export const KICKER = `${FONT_MONO} text-xs font-medium uppercase tracking-[0.14em] text-[#6E9AD6]`;
