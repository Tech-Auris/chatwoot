import ClinicBlock from './blocks/ClinicBlock.vue';
import UnitsBlock from './blocks/UnitsBlock.vue';
import InsurersBlock from './blocks/InsurersBlock.vue';
import ProceduresBlock from './blocks/ProceduresBlock.vue';
import ProfessionalsBlock from './blocks/ProfessionalsBlock.vue';
import ReviewBlock from './blocks/ReviewBlock.vue';

// The icon (lucide) and the content of each block of the guided setup.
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
  insurers: InsurersBlock,
  procedures: ProceduresBlock,
  professionals: ProfessionalsBlock,
  review: ReviewBlock,
};
