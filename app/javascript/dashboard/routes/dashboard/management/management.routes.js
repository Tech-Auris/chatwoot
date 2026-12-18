import store from 'dashboard/store';
import { frontendURL } from 'dashboard/helper/URLHelper';
import AgendaIndex from './agenda/Index.vue';
import PatientsIndex from './patients/Index.vue';
import PatientShow from './patients/Show.vue';
import MyAgendaIndex from './myAgenda/Index.vue';
import MyPatientsIndex from './myPatients/Index.vue';
import MyPatientShow from './myPatients/Show.vue';
import MedicalRecordIndex from './medicalRecord/Index.vue';
import ProposalsIndex from './proposals/Index.vue';
import ProposalShow from './proposals/Show.vue';
import FinancialIndex from './financial/Index.vue';

// The professional login's screens, and only theirs (no other route lists `professional`).
const professionalMeta = { permissions: ['professional'] };

const patientMeta = {
  permissions: ['administrator', 'manager', 'agent'],
  featureAccess: 'module.patients',
};

// The Prontuário menu. Pacientes is open to every account; the Agenda opens for every
// account with the menu (`agenda_enabled`): read from its ERP or calendar, or else
// the appointments the AI booked.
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
    {
      path: frontendURL('accounts/:accountId/my-agenda'),
      name: 'professional_my_agenda',
      component: MyAgendaIndex,
      meta: professionalMeta,
    },
    {
      path: frontendURL('accounts/:accountId/my-patients'),
      name: 'professional_my_patients',
      component: MyPatientsIndex,
      meta: professionalMeta,
    },
    {
      path: frontendURL('accounts/:accountId/my-patients/:patientId'),
      name: 'professional_my_patient_show',
      component: MyPatientShow,
      meta: professionalMeta,
    },
    {
      path: frontendURL('accounts/:accountId/management/medical-record'),
      name: 'management_medical_record',
      component: MedicalRecordIndex,
      meta: patientMeta,
    },
    {
      path: frontendURL('accounts/:accountId/management/proposals'),
      name: 'management_proposals',
      component: ProposalsIndex,
      meta: patientMeta,
    },
    {
      path: frontendURL('accounts/:accountId/management/proposals/:quoteId'),
      name: 'management_proposal_show',
      component: ProposalShow,
      meta: patientMeta,
    },
    {
      // Financeiro › Contas a receber; on Free the screen shows the sample.
      path: frontendURL('accounts/:accountId/management/financial'),
      name: 'management_financial',
      component: FinancialIndex,
      meta: {
        permissions: ['administrator', 'manager', 'agent'],
        featureAccess: 'module.financial',
      },
    },
  ],
};
