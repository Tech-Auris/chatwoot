import { useScreenTour } from '../useScreenTour';
import { isTourSeen } from 'dashboard/helper/clinicTours';

const ROUTE = 'clinic_overview_index';

const addTarget = target => {
  const element = document.createElement('div');
  element.dataset.tour = target;
  document.body.appendChild(element);
};

describe('useScreenTour', () => {
  beforeEach(() => {
    document.body.innerHTML = '';
    localStorage.clear();
    useScreenTour().close();
    localStorage.clear();
  });

  it('skips the steps whose element is not on the screen', () => {
    ['prontidao-barra', 'unidade-linha', 'botao-ajuda'].forEach(addTarget);
    const tour = useScreenTour();

    expect(tour.open(ROUTE)).toBe(true);
    expect(tour.total.value).toBe(3);
    expect(tour.currentStep.value.key).toBe('READINESS');
    expect(tour.i18nKey.value).toBe('OVERVIEW');
  });

  it('does not open without a tour or without targets', () => {
    const tour = useScreenTour();
    expect(tour.open('unknown_route')).toBe(false);
    expect(tour.open(ROUTE)).toBe(false);
    expect(tour.isOpen.value).toBe(false);
  });

  it('walks forward and back and marks the tour as seen at the end', () => {
    ['prontidao-barra', 'ferramenta-chip'].forEach(addTarget);
    const tour = useScreenTour();
    tour.open(ROUTE);

    tour.previous();
    expect(tour.index.value).toBe(0);
    tour.next();
    expect(tour.currentStep.value.key).toBe('TOOLS');
    tour.previous();
    expect(tour.currentStep.value.key).toBe('READINESS');
    tour.next();
    tour.next();

    expect(tour.isOpen.value).toBe(false);
    expect(isTourSeen(ROUTE)).toBe(true);
  });

  it('counts closing halfway as seen', () => {
    addTarget('prontidao-barra');
    const tour = useScreenTour();
    tour.open(ROUTE);
    expect(isTourSeen(ROUTE)).toBe(false);

    tour.close();
    expect(isTourSeen(ROUTE)).toBe(true);
  });
});
