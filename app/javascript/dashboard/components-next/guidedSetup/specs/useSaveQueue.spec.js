import { useSaveQueue } from '../useSaveQueue';
import { OVERLAY_DELAY_MS, useBlockingSave } from '../useBlockingSave';

describe('useSaveQueue', () => {
  it('runs the saves in order and keeps a failure until it is retried', async () => {
    const onError = vi.fn();
    const queue = useSaveQueue({ onError });
    const calls = [];
    let fail = true;

    queue.enqueue('a', 'salvar A', async () => calls.push('a'));
    queue.enqueue('b', 'salvar B', async () => {
      calls.push('b');
      if (fail) throw new Error('boom');
    });
    expect(queue.pending.value).toBe(2);
    expect(await queue.drain()).toBe(false);

    expect(calls).toEqual(['a', 'b']);
    expect(onError).toHaveBeenCalledWith('salvar B', expect.any(Error));
    expect(queue.firstFailure.value).toMatchObject({
      key: 'b',
      action: 'salvar B',
    });

    fail = false;
    queue.firstFailure.value.retry();
    expect(await queue.drain()).toBe(true);
    expect(queue.firstFailure.value).toBeNull();
    expect(queue.pending.value).toBe(0);
  });
});

describe('useBlockingSave', () => {
  afterEach(() => vi.useRealTimers());

  it('shows the overlay only when the save is slow and reports failures', async () => {
    vi.useFakeTimers();
    const onError = vi.fn();
    const saving = useBlockingSave({ onError });
    let finish;
    const run = saving.run('salvar a unidade', report => {
      report({ phrase: 'Organizando', done: 0, total: 1 });
      return new Promise(resolve => {
        finish = resolve;
      });
    });
    expect(saving.isSaving.value).toBe(true);
    expect(saving.isOverlayVisible.value).toBe(false);
    vi.advanceTimersByTime(OVERLAY_DELAY_MS);
    expect(saving.isOverlayVisible.value).toBe(true);
    expect(saving.progress.value).toMatchObject({ phrase: 'Organizando' });
    finish();
    expect(await run).toBe(true);
    expect(saving.isOverlayVisible.value).toBe(false);

    expect(
      await saving.run('salvar', () => Promise.reject(new Error('x')))
    ).toBe(false);
    expect(onError).toHaveBeenCalledWith('salvar', expect.any(Error));
  });
});
