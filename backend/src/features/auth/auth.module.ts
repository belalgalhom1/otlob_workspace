import { Module } from '@nestjs/common';
import { GuestGuard } from 'src/common/guards/guest.guard';
import { OtpModule } from '../otp/otp.module';
import { AuthController } from './auth.controller';
import { AuthSessionService } from './auth-session.service';
import { AuthService } from './auth.service';
import { SessionRevocationService } from './session-revocation.service';
import { SocialAuthService } from './social-auth.service';
import { JwtRtStrategy } from './strategies/jwt-rt.strategy';
import { JwtStrategy } from './strategies/jwt.strategy';

@Module({
  imports: [OtpModule],
  controllers: [AuthController],
  providers: [
    SessionRevocationService,
    AuthSessionService,
    SocialAuthService,
    AuthService,
    JwtStrategy,
    JwtRtStrategy,
    GuestGuard,
  ],
  exports: [AuthService, SessionRevocationService, AuthSessionService],
})
export class AuthModule {}
