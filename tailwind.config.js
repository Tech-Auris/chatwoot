const { slateDark } = require('@radix-ui/colors');
import { colors } from './theme/colors';
import { icons } from './theme/icons';
const defaultTheme = require('tailwindcss/defaultTheme');
const {
  iconsPlugin,
  getIconCollections,
} = require('@egoist/tailwindcss-icons');

const defaultSansFonts = [
  '-apple-system',
  'system-ui',
  'BlinkMacSystemFont',
  '"Segoe UI"',
  'Roboto',
  '"Helvetica Neue"',
  'Tahoma',
  'Arial',
  'sans-serif !important',
];

const tailwindConfig = {
  darkMode: 'class',
  content: [
    './enterprise/app/views/**/*.html.erb',
    './app/javascript/widget/**/*.vue',
    './app/javascript/v3/**/*.vue',
    './app/javascript/dashboard/**/*.vue',
    './app/javascript/portal/**/*.vue',
    './app/javascript/shared/**/*.vue',
    './app/javascript/survey/**/*.vue',
    './app/javascript/superadmin_pages/**/*.vue',
    './app/javascript/dashboard/components-next/**/*.vue',
    './app/javascript/dashboard/helper/**/*.js',
    './app/javascript/dashboard/composables/**/*.js',
    './app/javascript/dashboard/components-next/**/*.js',
    './app/javascript/dashboard/routes/dashboard/**/**/*.js',
    './app/views/**/*.html.erb',
  ],
  theme: {
    extend: {
      fontFamily: {
        sans: defaultSansFonts,
        // Design system fonts come from CSS vars set in shared/assets/fonts/red-hat.scss
        // (dashboard, login, super admin). Packs without it (widget, portal) keep Inter.
        inter: ['var(--font-text, Inter)', ...defaultSansFonts],
        interDisplay: [
          'var(--font-display, InterDisplay)',
          ...defaultSansFonts,
        ],
        display: ['var(--font-display, InterDisplay)', ...defaultSansFonts],
        mono: [
          'var(--font-mono, ui-monospace)',
          ...defaultTheme.fontFamily.mono.slice(1),
        ],
      },
      fontWeight: {
        420: 'var(--font-weight-420, 420)',
        440: 'var(--font-weight-440, 440)',
        460: 'var(--font-weight-460, 460)',
        520: 'var(--font-weight-520, 520)',
      },
      // lg (control) and xl (card) follow the Dashboard radii through vars set in
      // _next-colors.scss; packs without it (widget, portal) keep Tailwind's defaults.
      borderRadius: {
        lg: 'var(--radius-lg, 0.5rem)',
        xl: 'var(--radius-xl, 0.75rem)',
        card: '1rem',
        control: '0.625rem',
        nav: '0.75rem',
      },
      boxShadow: {
        card: '0 1px 2px rgba(33,46,78,.06), 0 1px 3px rgba(33,46,78,.08)',
        glass:
          '0 0 0 1px rgba(33,46,78,.06), 0 12px 32px -14px rgba(33,46,78,.28), 0 2px 6px rgba(33,46,78,.05), inset 0 1px 0 rgba(255,255,255,.95)',
        'glass-dark':
          '0 24px 60px rgba(5,7,12,.45), 0 6px 16px rgba(5,7,12,.3), inset 0 1px 0 rgba(255,255,255,.14)',
        'nav-active': '0 2px 12px -5px rgba(20,30,60,.18)',
        'btn-live':
          '0 0 0 1px rgba(110,154,214,.5), 0 6px 22px -4px rgba(62,114,196,.55)',
        aura: '0 0 0 1px rgb(var(--ring) / .25), 0 8px 28px -10px rgb(var(--ring) / .45)',
        glow: '0 0 12px 3px #bfd4ef, 0 0 26px 9px rgba(110,154,214,.55)',
      },
      backgroundImage: {
        'btn-live':
          'linear-gradient(135deg, rgb(var(--brand)) 0%, hsl(222 45% 16%) 100%)',
        'btn-live-dark':
          'linear-gradient(135deg, rgb(var(--brand)) 0%, #3e72c4 100%)',
        'app-ambient':
          'radial-gradient(52% 38% at 96% -6%, rgba(62,114,196,.2) 0%, rgba(123,163,214,.1) 45%, transparent 75%), radial-gradient(40% 30% at -4% 108%, rgba(191,212,239,.22) 0%, transparent 70%)',
        'app-ambient-dark':
          'radial-gradient(52% 38% at 96% -6%, rgba(62,114,196,.2) 0%, rgba(34,56,92,.12) 45%, transparent 75%)',
        'glow-stage':
          'radial-gradient(circle at 62% 42%, #f1f7ff 0%, #bfd4ef 11%, #6e9ad6 22%, #3e72c4 34%, #16243e 52%, transparent 72%)',
        'paper-stage':
          'radial-gradient(circle at 58% 46%, #16243e 0%, #274a86 14%, #3e72c4 28%, #7ba3d6 44%, #bfd4ef 60%, rgba(238,240,243,0) 80%)',
        'glow-fill': 'linear-gradient(90deg, #22385c, #3e72c4 55%, #bfd4ef)',
        'glow-fill-warn':
          'linear-gradient(90deg, #7a4a0a, #d97706 55%, #fcd9a0)',
        'glow-fill-bad':
          'linear-gradient(90deg, #6b1414, #dc2626 55%, #fbb5b5)',
        'glow-brand': 'linear-gradient(135deg, #16243e, #3e72c4)',
      },
      typography: {
        bubble: {
          css: {
            color: 'rgb(var(--slate-12))',
            lineHeight: '1.6',
            fontSize: '14px',
            '*': {
              '&:first-child': {
                marginTop: '0',
              },
            },
            overflowWrap: 'anywhere',

            strong: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
            },

            b: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
            },

            h1: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
              fontSize: '1.25rem',
              '&:first-child': {
                marginTop: '0',
              },
            },
            h2: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
              fontSize: '1rem',
              '&:first-child': {
                marginTop: '0',
              },
            },
            h3: {
              color: 'rgb(var(--slate-12))',
              fontWeight: '700',
              fontSize: '1rem',
              '&:first-child': {
                marginTop: '0',
              },
            },
            hr: {
              marginTop: '1.5em',
              marginBottom: '1.5em',
            },
            a: {
              color: 'rgb(var(--slate-12))',
              textDecoration: 'underline',
            },
            ul: {
              paddingInlineStart: '0.625em',
            },
            ol: {
              paddingInlineStart: '0.625em',
            },
            'ul li': {
              margin: '0 0 0.5em 1em',
              listStyleType: 'disc',
              '[dir="rtl"] &': {
                margin: '0 1em 0.5em 0',
              },
            },
            'ol li': {
              margin: '0 0 0.5em 1em',
              listStyleType: 'decimal',
              '[dir="rtl"] &': {
                margin: '0 1em 0.5em 0',
              },
            },
            blockquote: {
              color: 'rgb(var(--slate-11))',
              borderLeft: `4px solid rgb(var(--black-alpha-1))`,
              paddingLeft: '1em',
              '[dir="rtl"] &': {
                borderLeft: 'none',
                paddingLeft: '0',
                borderRight: `4px solid rgb(var(--black-alpha-1))`,
                paddingRight: '1em',
              },
              '[dir="ltr"] &': {
                borderRight: 'none',
                paddingRight: '0',
              },
            },
            code: {
              backgroundColor: 'rgb(var(--alpha-3))',
              color: 'rgb(var(--slate-11))',
              padding: '0.2em 0.4em',
              borderRadius: '4px',
              fontSize: '0.95em',
              '&::before': {
                content: `none`,
              },
              '&::after': {
                content: `none`,
              },
            },
            pre: {
              backgroundColor: 'rgb(var(--alpha-3))',
              padding: '1em',
              borderRadius: '6px',
              overflowX: 'auto',
            },
            table: {
              width: '100%',
              borderCollapse: 'collapse',
            },
            th: {
              padding: '0.75em',
              color: 'rgb(var(--slate-12))',
              border: `none`,
              textAlign: 'start',
              fontWeight: '600',
            },
            tr: {
              border: `none`,
            },
            td: {
              padding: '0.75em',
              border: `none`,
            },
            img: {
              maxWidth: '100%',
              height: 'auto',
              marginTop: 'unset',
              marginBottom: 'unset',
            },
          },
        },
      },
    },
    screens: {
      xs: '480px',
      sm: '640px',
      md: '768px',
      lg: '1024px',
      xl: '1280px',
      '2xl': '1536px',
      '3xl': '1900px',
      // Short or squarish windows (4:3/5:4 monitors), from the Dashboard
      compacta: { raw: '(max-height: 800px), (max-aspect-ratio: 8/5)' },
    },
    fontSize: {
      ...defaultTheme.fontSize,
      xxs: '0.625rem',
      '2xs': ['0.625rem', { lineHeight: '0.875rem' }],
    },
    colors: {
      transparent: 'transparent',
      white: '#fff',
      'modal-backdrop-light': 'rgba(0, 0, 0, 0.4)',
      'modal-backdrop-dark': 'rgba(0, 0, 0, 0.6)',
      current: 'currentColor',
      ...colors,
      body: slateDark.slate7,
    },
    keyframes: {
      ...defaultTheme.keyframes,
      marquee: {
        '0%': { transform: 'translateX(0)' },
        '100%': { transform: 'translateX(-100%)' },
      },
      wiggle: {
        '0%': { transform: 'translateX(0)' },
        '15%': { transform: 'translateX(0.375rem)' },
        '30%': { transform: 'translateX(-0.375rem)' },
        '45%': { transform: 'translateX(0.375rem)' },
        '60%': { transform: 'translateX(-0.375rem)' },
        '75%': { transform: 'translateX(0.375rem)' },
        '90%': { transform: 'translateX(-0.375rem)' },
        '100%': { transform: 'translateX(0)' },
      },
      'fade-in-up': {
        '0%': { opacity: 0, transform: 'translateY(0.5rem)' },
        '100%': { opacity: 1, transform: 'translateY(0)' },
      },
      'loader-pulse': {
        '0%': { opacity: 0.4 },
        '50%': { opacity: 1 },
        '100%': { opacity: 0.4 },
      },
      'card-select': {
        '0%, 100%': {
          transform: 'translateX(0)',
        },
        '50%': {
          transform: 'translateX(1px)',
        },
      },
      shake: {
        '0%, 100%': { transform: 'translateX(0)' },
        '25%': { transform: 'translateX(0.234375rem)' },
        '50%': { transform: 'translateX(-0.234375rem)' },
        '75%': { transform: 'translateX(0.234375rem)' },
      },
    },
    animation: {
      ...defaultTheme.animation,
      wiggle: 'wiggle 0.5s ease-in-out',
      'fade-in-up': 'fade-in-up 0.3s ease-out',
      'loader-pulse': 'loader-pulse 1.5s cubic-bezier(0.4, 0, 0.6, 1) infinite',
      'card-select': 'card-select 0.25s ease-in-out',
      marquee: 'marquee 30s linear infinite',
      shake: 'shake 0.3s ease-in-out 0s 2',
    },
  },
  plugins: [
    // eslint-disable-next-line
    require('@tailwindcss/typography'),
    // Hover-only affordances (actions revealed on hover) only on real pointers
    ({ addVariant }) =>
      addVariant('can-hover', '@media (hover: hover) and (pointer: fine)'),
    iconsPlugin({
      collections: {
        woot: { icons },
        ...getIconCollections([
          'lucide',
          'logos',
          'ri',
          'ph',
          'material-symbols',
          'teenyicons',
          'fluent',
        ]),
      },
    }),
  ],
};

module.exports = tailwindConfig;
