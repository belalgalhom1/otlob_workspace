import { Prisma } from '@prisma/client';

const RETRYABLE_PG_CODES = new Set(['40P01', '40001']);

export function isOrderNumberUniqueConflict(error: unknown): boolean {
  if (
    error instanceof Prisma.PrismaClientKnownRequestError &&
    error.code === 'P2002'
  ) {
    const target = (error.meta as { target?: string | string[] } | undefined)
      ?.target;
    const targetStr = Array.isArray(target) ? target.join(',') : String(target ?? '');
    if (targetStr.includes('orderNumber')) {
      return true;
    }
  }
  const message = error instanceof Error ? error.message : String(error ?? '');
  return message.includes('orders_orderNumber_key');
}

export function isRetryableOrderTxError(error: unknown): boolean {
  if (isOrderNumberUniqueConflict(error)) {
    return true;
  }
  if (error instanceof Prisma.PrismaClientKnownRequestError) {
    if (error.code === 'P2034') return true;
    const metaCode = (error.meta as { code?: string } | undefined)?.code;
    if (metaCode && RETRYABLE_PG_CODES.has(metaCode)) return true;
  }
  const rawCode = (error as { code?: string } | null)?.code;
  if (rawCode && RETRYABLE_PG_CODES.has(rawCode)) {
    return true;
  }
  const message = error instanceof Error ? error.message : String(error ?? '');
  return (
    message.includes('deadlock detected') ||
    message.includes('could not serialize access') ||
    message.includes('40P01') ||
    message.includes('40001')
  );
}

/**
 * Retries an order checkout database transaction on transient PostgreSQL
 * concurrency conflicts (deadlock `40P01`, serialization failure `40001`,
 * Prisma `P2034`, or `orderNumber` unique collision) with short jittered
 * backoff. Business errors (insufficient stock, active order limits, etc.)
 * are rethrown immediately without retrying.
 */
export async function runOrderTxWithRetry<T>(
  operation: (attempt: number) => Promise<T>,
  maxAttempts = 3,
): Promise<T> {
  let lastError: unknown;
  for (let attempt = 1; attempt <= maxAttempts; attempt++) {
    try {
      return await operation(attempt);
    } catch (error) {
      lastError = error;
      if (attempt >= maxAttempts || !isRetryableOrderTxError(error)) {
        throw error;
      }
      const delayMs = 25 * attempt + Math.floor(Math.random() * 30);
      await new Promise((resolve) => setTimeout(resolve, delayMs));
    }
  }
  throw lastError;
}
