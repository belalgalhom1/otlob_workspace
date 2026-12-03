import {
  ExecutionContext,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { Reflector } from '@nestjs/core';
import { AuthGuard } from '@nestjs/passport';
import { IS_PUBLIC_KEY } from '../decorators/public.decorator';
import { CommonErrors } from '../constants/response.constants';

@Injectable()
export class JwtAuthGuard extends AuthGuard('jwt') {
  constructor(private reflector: Reflector) {
    super();
  }

  async canActivate(context: ExecutionContext): Promise<boolean> {
    const isPublic = this.reflector.getAllAndOverride<boolean>(IS_PUBLIC_KEY, [
      context.getHandler(),
      context.getClass(),
    ]);

    if (isPublic) {
      const request = context.switchToHttp().getRequest<{
        headers?: Record<string, string | string[] | undefined>;
        _isPublicRoute?: boolean;
      }>();
      const authHeader = request?.headers?.authorization;
      if (
        typeof authHeader === 'string' &&
        authHeader.toLowerCase().startsWith('bearer ') &&
        authHeader.trim().length > 7
      ) {
        request._isPublicRoute = true;
        try {
          await super.canActivate(context);
        } catch {
          // Expired/invalid tokens on @Public() endpoints fall back cleanly
          // to anonymous access without blocking public callers.
        }
      }
      return true;
    }

    return (await super.canActivate(context)) as boolean;
  }

  handleRequest<TUser = any>(
    err: any,
    user: TUser,
    _info?: any,
    context?: ExecutionContext,
  ): TUser {
    const request = context
      ?.switchToHttp?.()
      ?.getRequest<{ _isPublicRoute?: boolean }>();
    if (request?._isPublicRoute) {
      if (err || !user) {
        return undefined as unknown as TUser;
      }
      return user;
    }
    if (err) {
      throw err;
    }
    if (!user) {
      throw new UnauthorizedException(CommonErrors.UNAUTHORIZED);
    }
    return user;
  }
}
