import {
  ExceptionFilter,
  Catch,
  ArgumentsHost,
  HttpException,
  HttpStatus,
  Logger,
} from '@nestjs/common';
import { Request, Response } from 'express';
import { Prisma } from '@prisma/client';
import { ApiResponseBuilder } from '../utils/api-response.builder';
import { ChatMediaErrors, CommonErrors } from '../constants/response.constants';

@Catch()
export class AllExceptionsFilter implements ExceptionFilter {
  private readonly logger = new Logger(AllExceptionsFilter.name);

  catch(exception: unknown, host: ArgumentsHost) {
    const ctx = host.switchToHttp();
    const response = ctx.getResponse<Response>();
    const request = ctx.getRequest<Request>();

    const status = this.getStatus(exception);

    const { messageKey, errors } = this.extractError(exception);

    const requestId = (request.headers['x-request-id'] as string) || 'unknown';

    const path = request.originalUrl;

    this.logError(
      exception,
      status,
      request,
      messageKey,
      requestId,
      path,
      errors,
    );

    const errorResponse = ApiResponseBuilder.error(
      status,
      messageKey,
      errors ?? undefined,
    );

    response.status(status).json(errorResponse);
  }

  private getStatus(exception: unknown): number {
    if (exception instanceof HttpException) {
      return exception.getStatus();
    }
    if (exception instanceof Prisma.PrismaClientKnownRequestError) {
      switch (exception.code) {
        case 'P2002':
          return HttpStatus.CONFLICT;
        case 'P2025':
          return HttpStatus.NOT_FOUND;
        default:
          return HttpStatus.BAD_REQUEST;
      }
    }
    return HttpStatus.INTERNAL_SERVER_ERROR;
  }

  private extractError(exception: unknown): {
    messageKey: string;
    errors: Record<string, string[]> | null;
  } {
    let messageKey = CommonErrors.UNKNOWN_ERROR;
    let errors: Record<string, string[]> | null = null;

    if (exception instanceof Prisma.PrismaClientKnownRequestError) {
      switch (exception.code) {
        case 'P2002':
          messageKey = CommonErrors.RESOURCE_ALREADY_EXISTS;
          break;
        case 'P2025':
          messageKey = CommonErrors.RESOURCE_NOT_FOUND;
          break;
        default:
          messageKey = CommonErrors.DATABASE_ERROR;
      }
      return { messageKey, errors };
    }

    if (!(exception instanceof HttpException)) {
      return { messageKey, errors };
    }

    const response = exception.getResponse();

    if (typeof response === 'string') {
      return { messageKey: this.normalizeMessageKey(response), errors };
    }

    if (typeof response === 'object' && response !== null) {
      const res = response as {
        key?: string;
        message?: string | string[] | Record<string, string[]>;
        errors?: Record<string, unknown> | null;
      };

      if (res.key) {
        messageKey = res.key;
      } else if (
        typeof res.message === 'object' &&
        !Array.isArray(res.message) &&
        res.message !== null
      ) {
        // Our custom ValidationPipe exceptionFactory produces a dictionary
        messageKey = CommonErrors.VALIDATION_ERROR;
        errors = res.message;
      } else if (Array.isArray(res.message)) {
        // Fallback for default array validation errors
        messageKey = CommonErrors.VALIDATION_ERROR;
        errors = this.parseValidationErrors(res.message);
      } else if (res.message) {
        messageKey = this.normalizeMessageKey(res.message);
      }

      // Custom structured details (e.g. which branches block a zone delete)
      // declared alongside `key`/`message` are passed through untouched so the
      // client can render actionable context instead of a bare key.
      if (res.errors && typeof res.errors === 'object') {
        errors = res.errors as Record<string, string[]>;
      }
    }

    return { messageKey, errors };
  }

  private normalizeMessageKey(raw: string): string {
    const trimmed = raw.trim();
    const lower = trimmed.toLowerCase();
    if (lower === 'unauthorized') {
      return CommonErrors.UNAUTHORIZED;
    }
    if (
      lower === 'forbidden' ||
      lower === 'forbidden resource' ||
      lower === 'access denied'
    ) {
      return CommonErrors.FORBIDDEN;
    }
    if (
      lower === 'too many requests' ||
      lower.startsWith('throttlerexception') ||
      lower.startsWith('too many requests')
    ) {
      return CommonErrors.TOO_MANY_REQUESTS;
    }
    if (lower === 'file too large') {
      return ChatMediaErrors.FILE_TOO_LARGE;
    }
    if (
      lower === 'bad request' ||
      lower.startsWith('validation failed')
    ) {
      return CommonErrors.VALIDATION_ERROR;
    }
    if (lower === 'not found' || lower.startsWith('cannot ')) {
      return CommonErrors.RESOURCE_NOT_FOUND;
    }
    if (lower === 'internal server error') {
      return CommonErrors.SERVER_ERROR;
    }
    return trimmed;
  }

  private parseValidationErrors(messages: unknown[]): Record<string, string[]> {
    const errors: Record<string, string[]> = {};

    if (!Array.isArray(messages)) return errors;

    messages.forEach((msg) => {
      const msgStr = typeof msg === 'string' ? msg : JSON.stringify(msg);
      // Ensure we split safely and extract field names gracefully
      const parts = msgStr.split(' ');
      const field = parts[0] || 'unknown';
      const errorMessage =
        parts.length > 1 ? parts.slice(1).join(' ') : 'is invalid';

      if (!errors[field]) {
        errors[field] = [];
      }
      errors[field].push(errorMessage);
    });

    return errors;
  }

  private logError(
    exception: unknown,
    status: number,
    request: Request,
    message: string,
    requestId: string,
    path: string,
    errors: Record<string, string[]> | null = null,
  ) {
    const base = `[${requestId}] ${request.method} ${path}`;
    if (
      status === HttpStatus.INTERNAL_SERVER_ERROR ||
      message === CommonErrors.DATABASE_ERROR
    ) {
      this.logger.error(
        `💥 ${base} -> ${status} | ${message}`,
        exception instanceof Error ? exception.stack : String(exception),
      );
    } else {
      if (
        status === 400 &&
        message === CommonErrors.VALIDATION_ERROR &&
        errors
      ) {
        // Format beautifully: email (must be an email), password (should not be empty)
        const formattedErrors = Object.entries(errors)
          .map(([field, msgs]) => `${field} (${msgs.join(', ')})`)
          .join(' | ');

        this.logger.warn(
          `⚠️ ${base} -> ${status} | Validation Error on fields: ${formattedErrors}`,
        );
      } else {
        this.logger.warn(`⚠️ ${base} -> ${status} | ${message}`);
      }
    }
  }
}
