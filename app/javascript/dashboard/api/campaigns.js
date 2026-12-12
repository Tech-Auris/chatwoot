/* global axios */
import ApiClient from './ApiClient';

class CampaignsAPI extends ApiClient {
  constructor() {
    super('campaigns', { accountScoped: true });
  }

  // Turns a CSV of contacts into the audience of a campaign about to be
  // created. Answers with the contact ids plus what the file produced, so the
  // form can show it before the campaign exists.
  importAudience(file) {
    const formData = new FormData();
    formData.append('file', file);

    // The global `axios` is the configured instance that carries the auth
    // headers; the bare npm module does not, and every request 401s.
    return axios.post(`${this.url}/import_audience`, formData, {
      headers: { 'Content-Type': 'multipart/form-data' },
    });
  }

  // Delivery report of a campaign: totals plus one row per message.
  report(campaignId, { page = 1, q = '', status = '' } = {}) {
    return axios.get(`${this.url}/${campaignId}/report`, {
      params: { page, q: q || undefined, status: status || undefined },
    });
  }

  // A recurring campaign: one row per date it went out (or was skipped).
  runs(campaignId) {
    return axios.get(`${this.url}/${campaignId}/runs`);
  }

  // Pause, resume or end ('end') a recurring campaign.
  changeRecurrence(campaignId, action) {
    return axios.post(`${this.url}/${campaignId}/${action}`);
  }

  // Lists who a campaign would reach, for either audience source, before the
  // campaign exists.
  audiencePreview({ labelIds = [], contactIds = [], audienceId, page = 1 }) {
    return axios.get(`${this.url}/audience_preview`, {
      params: {
        label_ids: labelIds,
        contact_ids: contactIds,
        audience_id: audienceId,
        page,
      },
    });
  }
}

export default new CampaignsAPI();
