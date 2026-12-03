import {
  Injectable,
  BadRequestException,
  HttpException,
  HttpStatus,
} from '@nestjs/common';
import { RedisService } from '../../infrastructure/redis/redis.service';
import {
  AuthErrors,
  CommonErrors,
} from 'src/common/constants/response.constants';
import * as crypto from 'crypto';

import { PlatformSettingsService } from '../platform-settings/platform-settings.service';

export type OtpPurpose = 'VERIFICATION' | 'PASSWORD_RESET' | 'EMAIL_CHANGE';

const HASHED_OTP_PREFIX = 'sha256:';

@Injectable()
export class OtpService {
  constructor(
    private redis: RedisService,
    private platformSettings: PlatformSettingsService,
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

  private hashOtp(
    purpose: OtpPurpose,
    normalizedIdentifier: string,
    code: string,
  ): string {
    const digest = crypto
      .createHash('sha256')
      .update(`${purpose.toLowerCase()}:${normalizedIdentifier}:${code}`)
      .digest('hex');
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

    if (storedValue.startsWith(HASHED_OTP_PREFIX)) {
      const expected = this.hashOtp(purpose, normalizedIdentifier, cleanCode);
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

  async generateOtp(
    identifier: string,
    purpose: OtpPurpose = 'VERIFICATION',
  ): Promise<string> {
    const normalized = this.normalizeIdentifier(identifier);
    const code = crypto.randomInt(100000, 999999).toString();
    const key = this.otpKey(purpose, normalized);
    const attemptsKey = this.attemptsKey(purpose, normalized);
    const rateKey = this.generationRateKey(purpose, normalized);

    const settings = await this.platformSettings.getSettings();
    const ttlSeconds = Number(settings.otpExpirySeconds ?? 900) || 900;
    const maxGenerations = Math.max(5, Number(settings.maxOtpAttempts ?? 5));

    if (typeof this.redis.incr === 'function') {
      const genCount = await this.redis.incr(rateKey);
      if (genCount === 1 && typeof this.redis.expire === 'function') {
        await this.redis.expire(rateKey, ttlSeconds);
      }
      if (typeof genCount === 'number' && genCount > maxGenerations) {
        throw new HttpException(
          CommonErrors.TOO_MANY_REQUESTS,
          HttpStatus.TOO_MANY_REQUESTS,
        );
      }
    }

    await this.redis.set(
      key,
      this.hashOtp(purpose, normalized, code),
      ttlSeconds,
    );
    await this.redis.del(attemptsKey);

    return code;
  }

  async validateOtp(
    identifier: string,
    code: string,
    purpose: OtpPurpose = 'VERIFICATION',
  ): Promise<boolean> {
    const normalized = this.normalizeIdentifier(identifier);
    const key = this.otpKey(purpose, normalized);
    const attemptsKey = this.attemptsKey(purpose, normalized);

    const settings = await this.platformSettings.getSettings();

    // Atomic increment to prevent concurrent brute-force attacks
    const attempts = await this.redis.incr(attemptsKey);
    if (attempts === 1) {
      await this.redis.expire(attemptsKey, settings.otpExpirySeconds);
    }

    if (attempts > settings.maxOtpAttempts) {
      await this.redis.del(key);
      throw new BadRequestException(AuthErrors.TOO_MANY_FAILED_OTP);
    }

    const storedCode = await this.redis.get(key);
    if (!this.matchesStoredOtp(storedCode, code, purpose, normalized)) {
      return false;
    }

    await this.redis.del(key);
    await this.redis.del(attemptsKey);
    return true;
  }

  async peekOtp(
    identifier: string,
    code: string,
    purpose: OtpPurpose = 'VERIFICATION',
  ): Promise<boolean> {
    const normalized = this.normalizeIdentifier(identifier);
    const key = this.otpKey(purpose, normalized);
    const attemptsKey = this.attemptsKey(purpose, normalized);

    const settings = await this.platformSettings.getSettings();

    // Atomic increment to prevent concurrent brute-force attacks
    const attempts = await this.redis.incr(attemptsKey);
    if (attempts === 1) {
      await this.redis.expire(attemptsKey, settings.otpExpirySeconds);
    }

    if (attempts > settings.maxOtpAttempts) {
      await this.redis.del(key);
      throw new BadRequestException(AuthErrors.TOO_MANY_FAILED_OTP);
    }

    const storedCode = await this.redis.get(key);
    return this.matchesStoredOtp(storedCode, code, purpose, normalized);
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
