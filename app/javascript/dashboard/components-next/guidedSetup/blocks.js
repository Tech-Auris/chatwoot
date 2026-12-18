import ClinicBlock from './blocks/ClinicBlock.vue';
import UnitsBlock from './blocks/UnitsBlock.vue';
import PendingBlock from './blocks/PendingBlock.vue';
import ReviewBlock from './blocks/ReviewBlock.vue';

// The icon (lucide) and the content of each block of the guided setup. Blocks 3–5 are
// placeholders until the next story swaps in their screens (see useGuidedSetup.js).
export const BLOCK_ICONS = {
  clinic: 'i-lucide-building-2',
  units: 'i-lucide-map-pin',
  insurers: 'i-lucide-shield-check',
  procedures: 'i-lucide-stethoscope',
  professionals: 'i-lucide-users',
  review: 'i-lucide-check',
};

export const BLOCK_COMPONENTS = {
  clinic: ClinicBlock,
  units: UnitsBlock,
  insurers: PendingBlock,
  procedures: PendingBlock,
  professionals: PendingBlock,
  review: ReviewBlock,
};
