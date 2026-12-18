/* global axios */
import ApiClient from './ApiClient';

// A click of a Free account on a padlock (`lock_click`) or on "Contratar o
// Prontuário Auris" (`contract_click`), with the screen it came from.
class PlanUpgradeEventsAPI extends ApiClient {
  constructor() {
    super('plan_upgrade_events', { accountScoped: true });
  }

  create({ kind, screen }) {
    return axios.post(this.url, { kind, screen });
  }
}

export default new PlanUpgradeEventsAPI();
