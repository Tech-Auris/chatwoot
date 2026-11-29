import { BLOCK_TYPES, isValidWebhookUrl, outputsFor } from '../blockTypes';

const handles = node => outputsFor(node).map(output => output.handle);

describe('blockTypes', () => {
  it('gives the menu one output per option plus invalid and an optional no_reply', () => {
    const node = {
      type: 'menu',
      data: {
        options: [
          { id: 'a', title: 'Agendar' },
          { id: 'b', title: '' },
        ],
      },
    };

    const outputs = outputsFor(node);

    expect(handles(node)).toEqual(['opt_a', 'opt_b', 'invalid', 'no_reply']);
    expect(outputs[0].label).toBe('Agendar');
    expect(outputs[1].labelParams).toEqual({ n: 2 });
    expect(outputs.find(output => output.handle === 'no_reply').optional).toBe(
      true
    );
  });

  it('gives the condition one output per branch plus else', () => {
    const node = {
      type: 'condition',
      data: { branches: [{ id: 'x', name: 'VIP', rules: [] }, { id: 'y' }] },
    };

    expect(handles(node)).toEqual(['branch_x', 'branch_y', 'else']);
  });

  it('switches schedule outputs with the mode', () => {
    const ranges = {
      type: 'schedule',
      data: { mode: 'ranges', ranges: [{ id: 'm' }, { id: 't' }] },
    };
    const inboxHours = { type: 'schedule', data: { mode: 'inbox_hours' } };

    expect(handles(ranges)).toEqual(['range_m', 'range_t', 'default']);
    expect(handles(inboxHours)).toEqual(['open', 'closed']);
  });

  it('has an optional transferred output on the Secretária and none on terminal blocks', () => {
    expect(outputsFor({ type: 'secretary', data: {} })).toEqual([
      expect.objectContaining({ handle: 'transferred', optional: true }),
    ]);
    expect(outputsFor({ type: 'transfer', data: {} })).toEqual([]);
    expect(outputsFor({ type: 'end', data: {} })).toEqual([]);
  });

  it('marks the waiting block types', () => {
    const waiting = Object.entries(BLOCK_TYPES)
      .filter(([, block]) => block.waits)
      .map(([type]) => type);

    expect(waiting).toEqual([
      'question',
      'menu',
      'template',
      'wait',
      'secretary',
    ]);
  });

  it('accepts only public https webhook URLs', () => {
    expect(isValidWebhookUrl('https://api.example.com/hook')).toBe(true);
    expect(isValidWebhookUrl('http://api.example.com/hook')).toBe(false);
    expect(isValidWebhookUrl('https://localhost/hook')).toBe(false);
    expect(isValidWebhookUrl('https://192.168.0.10/hook')).toBe(false);
    expect(isValidWebhookUrl('not a url')).toBe(false);
  });

  it('rejects waits longer than 30 days', () => {
    const node = {
      id: 'n_w',
      type: 'wait',
      data: { mode: 'duration', amount: 31, unit: 'days' },
    };

    expect(BLOCK_TYPES.wait.validate(node)).toEqual([
      expect.objectContaining({ code: 'wait_too_long', node_id: 'n_w' }),
    ]);
  });
});
