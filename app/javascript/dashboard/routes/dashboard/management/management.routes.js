import store from 'dashboard/store';
import { frontendURL } from 'dashboard/helper/URLHelper';
import AgendaIndex from './agenda/Index.vue';
import PatientsIndex from './patients/Index.vue';
import PatientShow from './patients/Show.vue';

const patientMeta = {
  permissions: ['administrator', 'manager', 'agent'],
  featureAccess: 'module.patients',
};

// The Prontuário menu. Pacientes is open to every account; the Agenda opens for any
// account whose ERP or calendar has an agenda source (`agenda_enabled`), even without the ERP itself.
export default {
  routes: [
    {
      path: frontendURL('accounts/:accountId/management/patients'),
      name: 'management_patients',
      component: PatientsIndex,
      meta: patientMeta,
    },
    {
      path: frontendURL('accounts/:accountId/management/patients/new'),
      name: 'management_patient_new',
      component: PatientShow,
      meta: patientMeta,
    },
    {
      path: frontendURL('accounts/:accountId/management/patients/:patientId'),
      name: 'management_patient_show',
      component: PatientShow,
      meta: patientMeta,
    },
    {
      path: frontendURL('accounts/:accountId/management/agenda'),
      name: 'management_agenda',
      component: AgendaIndex,
      meta: {
        permissions: ['administrator', 'manager', 'agent'],
        featureAccess: 'module.erp_agenda',
      },
      beforeEnter: (to, from, next) => {
        const accountId = Number(to.params.accountId);
        const account = store.getters['accounts/getAccount'](accountId);
        if (account?.agenda_enabled !== true) {
          next({ name: 'home', params: { accountId } });
          return;
        }
        next();
      },
    },
  ],
};
