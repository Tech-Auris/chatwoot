import { describe, it, beforeEach, expect, vi } from 'vitest';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import ActionCableConnector from '../actionCable';
import { useCallsStore } from 'dashboard/stores/calls';
import {
  applyOutboundAnswer,
  cleanupWhatsappSession,
  isLocalWhatsappCall,
} from 'dashboard/composables/useWhatsappCallSession';

vi.mock('dashboard/stores/calls', () => {
  const store = {
    calls: [],
    addCall: vi.fn(),
    removeCall: vi.fn(),
    setCallActive: vi.fn(),
  };
  return { useCallsStore: () => store };
});

vi.mock('dashboard/composables/useWhatsappCallSession', () => ({
  applyOutboundAnswer: vi.fn(),
  cleanupWhatsappSession: vi.fn(),
  isLocalWhatsappCall: vi.fn(),
}));

vi.mock('shared/helpers/mitt', () => ({
  emitter: {
    emit: vi.fn(),
  },
}));

vi.mock('dashboard/composables/useImpersonation', () => ({
  useImpersonation: () => ({
    isImpersonating: { value: false },
  }),
}));

global.chatwootConfig = {
  websocketURL: 'wss://test.chatwoot.com',
};

describe('ActionCableConnector - Copilot Tests', () => {
  let store;
  let actionCable;
  let mockDispatch;

  beforeEach(() => {
    vi.clearAllMocks();
    mockDispatch = vi.fn();
    store = {
      $store: {
        dispatch: mockDispatch,
        getters: {
          getCurrentAccountId: 1,
        },
      },
    };

    actionCable = ActionCableConnector.init(store.$store, 'test-token');
  });
  describe('contact.group_synced event handler', () => {
    it('should register the contact.group_synced event handler', () => {
      expect(Object.keys(actionCable.events)).toContain('contact.group_synced');
      expect(actionCable.events['contact.group_synced']).toBe(
        actionCable.onContactGroupSynced
      );
    });

    it('should dispatch groupMembers/setGroupMembers with contact id and members from payload', () => {
      const groupSyncedData = {
        id: 42,
        name: 'Test Group',
        account_id: 1,
        group_members: [
          {
            id: 1,
            role: 'admin',
            is_active: true,
            contact: {
              id: 10,
              name: 'Alice',
              phone_number: '+1234567890',
              thumbnail: null,
            },
          },
          {
            id: 2,
            role: 'member',
            is_active: true,
            contact: {
              id: 11,
              name: 'Bob',
              phone_number: '+0987654321',
              thumbnail: null,
            },
          },
        ],
      };

      actionCable.onReceived({
        event: 'contact.group_synced',
        data: groupSyncedData,
      });

      expect(mockDispatch).toHaveBeenCalledWith(
        'groupMembers/setGroupMembers',
        {
          contactId: 42,
          members: groupSyncedData.group_members,
        }
      );
    });
  });

  describe('copilot event handlers', () => {
    it('should register the copilot.message.created event handler', () => {
      expect(Object.keys(actionCable.events)).toContain(
        'copilot.message.created'
      );
      expect(actionCable.events['copilot.message.created']).toBe(
        actionCable.onCopilotMessageCreated
      );
    });

    it('should handle the copilot.message.created event through the ActionCable system', () => {
      const copilotData = {
        id: 2,
        content: 'This is a copilot message from ActionCable',
        conversation_id: 456,
        created_at: '2025-05-27T15:58:04-06:00',
        account_id: 1,
      };
      actionCable.onReceived({
        event: 'copilot.message.created',
        data: copilotData,
      });
      expect(mockDispatch).toHaveBeenCalledWith(
        'copilotMessages/upsert',
        copilotData
      );
    });
  });

  describe('flow_execution.updated event handler', () => {
    it('patches the conversation by display_id and tells the open panel', () => {
      const flowExecution = {
        id: 9,
        flow_name: 'Triagem',
        waiting_for: 'reply',
      };
      actionCable.onReceived({
        event: 'flow_execution.updated',
        data: {
          id: 1001,
          display_id: 42,
          account_id: 1,
          flow_execution: flowExecution,
        },
      });
      expect(mockDispatch).toHaveBeenCalledWith(
        'updateConversationFlowExecution',
        { conversationId: 42, flowExecution }
      );
      expect(emitter.emit).toHaveBeenCalledWith(
        BUS_EVENTS.FLOW_EXECUTION_UPDATED,
        { conversationId: 42 }
      );
    });
  });

  describe('conversation.hidden', () => {
    it('drops the conversation from the list', () => {
      actionCable.onReceived({
        event: 'conversation.hidden',
        data: { id: 7, account_id: 1 },
      });

      expect(mockDispatch).toHaveBeenCalledWith('removeConversation', 7);
    });
  });

  describe('feature_access.changed', () => {
    it('asks the dashboard to read the member features again', () => {
      actionCable.onReceived({
        event: 'feature_access.changed',
        data: { account_id: 1 },
      });

      expect(emitter.emit).toHaveBeenCalledWith(
        BUS_EVENTS.FEATURE_ACCESS_CHANGED
      );
    });
  });

  describe('WhatsApp voice_call events', () => {
    const incoming = {
      provider: 'whatsapp',
      id: 7,
      call_id: 'wacid_1',
      conversation_id: 3,
      inbox_id: 2,
      sdp_offer: 'offer',
      ice_servers: [],
      caller: { name: 'Mariana' },
    };

    it('rings an incoming call when the agent is online', () => {
      store.$store.getters.getCurrentUserAvailability = 'online';
      actionCable.onVoiceCallIncoming(incoming);

      expect(useCallsStore().addCall).toHaveBeenCalledWith(
        expect.objectContaining({
          callSid: 'wacid_1',
          callId: 7,
          provider: 'whatsapp',
          callDirection: 'inbound',
          sdpOffer: 'offer',
        })
      );
    });

    it('does not ring an agent who is busy', () => {
      store.$store.getters.getCurrentUserAvailability = 'busy';
      actionCable.onVoiceCallIncoming(incoming);

      expect(useCallsStore().addCall).not.toHaveBeenCalled();
    });

    it('applies the SDP answer of an outbound call', async () => {
      await actionCable.onVoiceCallOutboundConnected({
        provider: 'whatsapp',
        id: 7,
        sdp_answer: 'answer',
      });

      expect(applyOutboundAnswer).toHaveBeenCalledWith(7, 'answer');
    });

    it('tears down WebRTC only in the tab that owns the ended call', () => {
      isLocalWhatsappCall.mockReturnValue(false);
      actionCable.onVoiceCallEnded({
        provider: 'whatsapp',
        id: 7,
        call_id: 'wacid_1',
      });

      expect(cleanupWhatsappSession).not.toHaveBeenCalled();
      expect(useCallsStore().removeCall).toHaveBeenCalledWith('wacid_1');
    });
  });
});
