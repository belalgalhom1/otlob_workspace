import type { JobsOptions, Queue } from 'bullmq';
import { ORDER_JOBS } from '../../infrastructure/queue/queues.constants';

const STALE_TERMINAL_JOB_STATES = new Set<string>(['completed', 'failed']);

/**
 * Enqueues an `ORDER_JOBS.DISPATCH` wave with a deterministic `jobId` while
 * purging any leftover `completed` or `failed` job carrying the same ID from
 * a prior search cycle (e.g. `retryCustomOrderSearch` or `StuckOrderMonitor`
 * wrap-around after `maxAttempts`). Active, waiting, and delayed jobs keep
 * their deduplication guarantee so parallel wave chains can never multiply.
 */
export async function enqueueDispatchWaveSafely(
  queue: Pick<Queue, 'add'> & Partial<Pick<Queue, 'getJob'>>,
  payload: Record<string, unknown>,
  options: JobsOptions,
): Promise<void> {
  const jobId = options.jobId;
  if (jobId && typeof queue.getJob === 'function') {
    const existing = await queue.getJob(jobId).catch(() => null);
    if (existing && typeof existing.getState === 'function') {
      const state = await existing.getState().catch(() => null);
      if (state && STALE_TERMINAL_JOB_STATES.has(state)) {
        await existing.remove().catch(() => undefined);
      }
    }
  }

  await queue.add(ORDER_JOBS.DISPATCH, payload, options);
}
