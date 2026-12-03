import { Permission, Role } from '@prisma/client';

export interface JwtAccessPayload {
  sub: string;
  sid: string;
  role: Role;
  verified: boolean;
  permissions?: Permission[];
  iatMs?: number;
  iat?: number;
}

export interface JwtRefreshPayload {
  sub: string;
  sid: string;
}
