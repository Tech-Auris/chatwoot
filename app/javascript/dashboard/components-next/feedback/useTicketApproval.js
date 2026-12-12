import { computed } from 'vue';
import { useAccount } from 'dashboard/composables/useAccount';
import { usePolicy } from 'dashboard/composables/usePolicy';

// Manager approval of tickets: whether the account holds the team's tickets
// for approval (`ticket_approval_required`) and whether the current member
// may approve them (`tickets.approve`, FeatureAccess on the server).
export function useTicketApproval() {
  const { currentAccount } = useAccount();
  const { checkFeatureAccess } = usePolicy();

  const approvalRequired = computed(
    () => currentAccount.value?.settings?.ticket_approval_required === true
  );
  const canApprove = computed(() => checkFeatureAccess('tickets.approve'));

  return { approvalRequired, canApprove };
}
