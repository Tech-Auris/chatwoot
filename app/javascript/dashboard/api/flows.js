/* global axios */
import ApiClient from './ApiClient';

class FlowsAPI extends ApiClient {
  constructor() {
    super('flows', { accountScoped: true });
  }

  templates() {
    return axios.get(`${this.url}/templates`);
  }

  runNow(flowId) {
    return axios.post(`${this.url}/${flowId}/run_now`);
  }

  assistant(flowId, payload) {
    return axios.post(`${this.url}/${flowId}/assistant`, payload);
  }

  archive(flowId) {
    return axios.post(`${this.url}/${flowId}/archive`);
  }

  unarchive(flowId) {
    return axios.post(`${this.url}/${flowId}/unarchive`);
  }

  duplicate(flowId) {
    return axios.post(`${this.url}/${flowId}/duplicate`);
  }

  import(flow, folderId) {
    return axios.post(
      `${this.url}/import`,
      folderId ? { flow, folder_id: folderId } : { flow }
    );
  }

  export(flowId) {
    return axios.get(`${this.url}/${flowId}/export`);
  }

  publish(flowId) {
    return axios.post(`${this.url}/${flowId}/publish`);
  }

  validate(flowId, draftGraph) {
    return axios.post(`${this.url}/${flowId}/validate`, {
      draft_graph: draftGraph,
    });
  }

  test(flowId, conversationId) {
    return axios.post(`${this.url}/${flowId}/test`, {
      conversation_id: conversationId,
    });
  }

  stopExecutions(flowId) {
    return axios.post(`${this.url}/${flowId}/stop_executions`);
  }

  getExecutions(flowId, params) {
    return axios.get(`${this.url}/${flowId}/executions`, { params });
  }

  getExecution(flowId, executionId) {
    return axios.get(`${this.url}/${flowId}/executions/${executionId}`);
  }

  uploadAttachment(flowId, file) {
    const formData = new FormData();
    formData.append('attachment', file);
    return axios.post(`${this.url}/${flowId}/attachments`, formData, {
      headers: { 'Content-Type': 'multipart/form-data' },
    });
  }

  getConversationExecutions(conversationDisplayId) {
    return axios.get(
      `${this.baseUrl()}/conversations/${conversationDisplayId}/flow_executions`
    );
  }

  startInConversation(conversationDisplayId, flowId) {
    return axios.post(
      `${this.baseUrl()}/conversations/${conversationDisplayId}/flow_executions`,
      { flow_id: flowId }
    );
  }

  // Runs of every flow of the account (the Fluxos screen's "Execuções" tab).
  getAccountExecutions(params) {
    return axios.get(`${this.baseUrl()}/flow_executions`, { params });
  }

  stopExecution(executionId) {
    return axios.post(`${this.baseUrl()}/flow_executions/${executionId}/stop`);
  }
}

export default new FlowsAPI();
