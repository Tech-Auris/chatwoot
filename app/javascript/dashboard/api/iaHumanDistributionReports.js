/* global axios */
import ApiClient from './ApiClient';

class IaHumanDistributionReportsAPI extends ApiClient {
  constructor() {
    super('ia_human_distribution_reports', {
      accountScoped: true,
      apiVersion: 'v2',
    });
  }

  fetch(filters) {
    return axios.get(this.url, { params: this.params(filters) });
  }

  exportCsv(filters) {
    return axios.get(`${this.url}.csv`, { params: this.params(filters) });
  }

  fetchDistribution(filters) {
    return axios.get(`${this.url}/distribution`, {
      params: this.params(filters),
    });
  }

  exportDistributionCsv(filters) {
    return axios.get(`${this.url}/distribution.csv`, {
      params: this.params(filters),
    });
  }

  // eslint-disable-next-line class-methods-use-this
  params({
    from,
    to,
    inboxId,
    dateBasis,
    reason,
    teamId,
    agentId,
    firstReply,
    statusTag,
    sort,
    direction,
    page,
  }) {
    return {
      from,
      to,
      inbox_id: inboxId || undefined,
      date_basis: dateBasis,
      reason: reason || undefined,
      team_id: teamId || undefined,
      agent_id: agentId || undefined,
      first_reply: firstReply || undefined,
      status_tag: statusTag || undefined,
      sort: sort || undefined,
      direction: direction || undefined,
      page,
    };
  }
}

export default new IaHumanDistributionReportsAPI();
