import {
  Injectable,
  BadRequestException,
  HttpException,
  HttpStatus,
  Optional,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { RedisService } from '../../infrastructure/redis/redis.service';
import {
  AuthErrors,
  CommonErrors,
} from 'src/common/constants/response.constants';
import * as crypto from 'crypto';

import { PlatformSettingsService } from '../platform-settings/platform-settings.service';

export type OtpPurpose = 'VERIFICATION' | 'PASSWORD_RESET' | 'EMAIL_CHANGE';

const HASHED_OTP_PREFIX = 'sha256:';
const HMAC_OTP_PREFIX = 'hmac256:';

@Injectable()
export class OtpService {
  constructor(
    private redis: RedisService,
    private platformSettings: PlatformSettingsService,
    @Optional() private config?: ConfigService,
  ) {}

  private normalizeIdentifier(identifier: string): string {
    return identifier.trim().toLowerCase();
  }

  private otpKey(purpose: OtpPurpose, normalizedIdentifier: string): string {
    return `otp:${purpose.toLowerCase()}:${normalizedIdentifier}`;
  }

  private attemptsKey(
    purpose: OtpPurpose,
    normalizedIdentifier: string,
  ): string {
    return `otp:attempts:${purpose.toLowerCase()}:${normalizedIdentifier}`;
  }

  private generationRateKey(
    purpose: OtpPurpose,
    normalizedIdentifier: string,
  ): string {
    return `otp:gen_rate:${purpose.toLowerCase()}:${normalizedIdentifier}`;
  }

  private getHmacSecret(): string | null {
    const configured =
      this.config?.get<string>('JWT_ACCESS_SECRET') ??
      process.env.JWT_ACCESS_SECRET;
    return configured && configured.trim().length > 0
      ? configured.trim()
      : null;
  }

  private hashOtp(
    purpose: OtpPurpose,
    normalizedIdentifier: string,
    code: string,
    mode: 'hmac' | 'sha256' = this.getHmacSecret() ? 'hmac' : 'sha256',
  ): string {
    const payload = `${purpose.toLowerCase()}:${normalizedIdentifier}:${code}`;
    if (mode === 'hmac') {
      const secret = this.getHmacSecret();
      if (secret) {
        const digest = crypto
          .createHmac('sha256', secret)
          .update(payload)
          .digest('hex');
        return `${HMAC_OTP_PREFIX}${digest}`;
      }
    }
    const digest = crypto.createHash('sha256').update(payload).digest('hex');
    return `${HASHED_OTP_PREFIX}${digest}`;
  }

  private matchesStoredOtp(
    storedValue: string | null,
    candidateCode: string,
    purpose: OtpPurpose,
    normalizedIdentifier: string,
  ): boolean {
    if (!storedValue || typeof candidateCode !== 'string') {
      return false;
    }
    const cleanCode = candidateCode.trim();
    if (!cleanCode) return false;

    if (
      storedValue.startsWith(HMAC_OTP_PREFIX) ||
      storedValue.startsWith(HASHED_OTP_PREFIX)
    ) {
      const expected = storedValue.startsWith(HMAC_OTP_PREFIX)
        ? this.hashOtp(purpose, normalizedIdentifier, cleanCode, 'hmac')
        : this.hashOtp(purpose, normalizedIdentifier, cleanCode, 'sha256');
      const storedBuf = Buffer.from(storedValue, 'utf8');
      const expectedBuf = Buffer.from(expected, 'utf8');
      if (storedBuf.length !== expectedBuf.length) return false;
      return crypto.timingSafeEqual(storedBuf, expectedBuf);
    }

    if (storedValue.length !== cleanCode.length) {
      return false;
    }

    return crypto.timingSafeEqual(
      Buffer.from(storedValue, 'utf8'),
      Buffer.from(cleanCode, 'utf8'),
    );
  }

  private async incrementCounter(
    key: string,
    ttlSeconds: number,
  ): Promise<number> {
    if (typeof this.redis.incrementWindow === 'function') {
      return this.redis.incrementWindow(key, ttlSeconds);
    }
    const count = await this.redis.incr(key);
    if (count === 1 && typeof this.redis.expire === 'function') {
      await this.redis.expire(key, ttlSeconds);
    }
    return count;
  }

  /**
   * Enforces the per-identifier OTP generation quota without storing an OTP or
   * revealing whether an unauthenticated contact exists in the database.
   */
  async enforceGenerationRateLimit(
    identifier: string,
    purpose: OtpPurpose = 'VERIFICATION',
  ): Promise<{ ttlSeconds: number }> {
    const normalized = this.normalizeIdentifier(identifier);
    const rateKey = this.generationRateKey(purpose, normalized);
    const settings = await this.platformSettings.getSettings();
    const ttlSeconds = Math.max(
      60,
      Number(settings.otpExpirySeconds ?? 900) || 900,
    );
    const maxGenerations = Math.max(5, Number(settings.maxOtpAttempts ?? 5));

    const genCount = await this.incrementCounter(rateKey, ttlSeconds);
    if (typeof genCount === 'number' && genCount > maxGenerations) {
      throw new HttpException(
        CommonErrors.TOO_MANY_REQUESTS,
        HttpStatus.TOO_MANY_REQUESTS,
      );
    }

    return { ttlSeconds };
  }

  async generateOtp(
    identifier: string,
    purpose: OtpPurpose = 'VERIFICATION',
  ): Promise<string> {
    const normalized = this.normalizeIdentifier(identifier);
    const key = this.otpKey(purpose, normalized);
    const attemptsKey = this.attemptsKey(purpose, normalized);

    // Rate-limit FIRST before overwriting any live OTP or clearing attempts.
    const { ttlSeconds } = await this.enforceGenerationRateLimit(
      normalized,
      purpose,
    );

    const code = crypto.randomInt(100000, 1_000_000).toString();
    await this.redis.set(
      key,
      this.hashOtp(purpose, normalized, code),
      ttlSeconds,
    );
    await this.redis.del(attemptsKey);

    return code;
  }

  private async verifyAndTrackAttempts(
    identifier: string,
    code: string,
    purpose: OtpPurpose,
    consumeOnSuccess: boolean,
  ): Promise<boolean> {
    const normalized = this.normalizeIdentifier(identifier);
    const key = this.otpKey(purpose, normalized);
    const attemptsKey = this.attemptsKey(purpose, normalized);

    const settings = await this.platformSettings.getSettings();
    const ttlSeconds = Math.max(
      60,
      Number(settings.otpExpirySeconds ?? 900) || 900,
    );
    const maxAttempts = Math.max(1, Number(settings.maxOtpAttempts ?? 5));

    const attempts = await this.incrementCounter(attemptsKey, ttlSeconds);

    if (attempts > maxAttempts) {
      await this.redis.del(key);
      throw new BadRequestException(AuthErrors.TOO_MANY_FAILED_OTP);
    }

    const storedCode = await this.redis.get(key);
    if (!this.matchesStoredOtp(storedCode, code, purpose, normalized)) {
      return false;
    }

    if (consumeOnSuccess) {
      await this.redis.del(key);
      await this.redis.del(attemptsKey);
    }
    return true;
  }

  validateOtp(
    identifier: string,
    code: string,
    purpose: OtpPurpose = 'VERIFICATION',
  ): Promise<boolean> {
    return this.verifyAndTrackAttempts(identifier, code, purpose, true);
  }

  peekOtp(
    identifier: string,
    code: string,
    purpose: OtpPurpose = 'VERIFICATION',
  ): Promise<boolean> {
    return this.verifyAndTrackAttempts(identifier, code, purpose, false);
  }

  async deleteOtp(
    identifier: string,
    purpose: OtpPurpose = 'VERIFICATION',
  ): Promise<void> {
    const normalized = this.normalizeIdentifier(identifier);
    const key = this.otpKey(purpose, normalized);
    const attemptsKey = this.attemptsKey(purpose, normalized);
    await this.redis.del(key);
    await this.redis.del(attemptsKey);
  }
}
