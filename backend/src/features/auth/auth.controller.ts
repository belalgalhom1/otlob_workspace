import {
  Body,
  Controller,
  Post,
  Delete,
  Param,
  HttpCode,
  HttpStatus,
  UseGuards,
  Req,
  BadRequestException,
} from '@nestjs/common';
import { Throttle } from '@nestjs/throttler';
import { AuthGuard } from '@nestjs/passport';
import { AuthService } from './auth.service';
import {
  LoginDto,
  RegisterDto,
  SendOtpDto,
  VerifyOtpDto,
  ForgotPasswordDto,
  ResetPasswordDto,
  LogoutDto,
  SocialLoginDto,
  RequestVendorMemberActivationDto,
  CompleteVendorMemberActivationDto,
} from './dto/auth.dto';
import { Guest } from 'src/common/decorators/guest.decorator';
import { Public } from 'src/common/decorators/public.decorator';
import { UnverifiedAllowed } from 'src/common/decorators/unverified-allowed.decorator';
import { CurrentUser } from 'src/common/decorators/current-user.decorator';
import { ApiStandardResponse } from 'src/common/decorators/api-response.decorator';
import { AuthErrors } from 'src/common/constants/response.constants';
import type {
  JwtAccessPayload,
  JwtRefreshPayload,
} from 'src/common/interfaces/jwt-payload.interface';
import { ApiTags, ApiOperation, ApiBearerAuth } from '@nestjs/swagger';

@ApiTags('Authentication')
@Controller('auth')
export class AuthController {
  constructor(private authService: AuthService) {}

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('register')
  @ApiOperation({ summary: 'Register a new user' })
  @ApiStandardResponse()
  register(@Body() dto: RegisterDto, @Req() req: any) {
    if (dto.role && dto.role !== 'CUSTOMER') {
      throw new BadRequestException(AuthErrors.ONLY_CUSTOMER_REGISTRATION);
    }
    dto.role = 'CUSTOMER'; // Force CUSTOMER role
    dto.vendorId = undefined;
    dto.vendorRole = undefined;
    return this.authService.register(dto, false, {
      ipAddress: req?.ip,
      userAgent: req?.headers?.['user-agent'],
    });
  }

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('login')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Login with email and password' })
  @ApiStandardResponse()
  login(@Body() dto: LoginDto, @Req() req: any) {
    return this.authService.login(dto, {
      ipAddress: req?.ip,
      userAgent: req?.headers?.['user-agent'],
    });
  }

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('social')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Login with OAuth provider (Google/Apple)' })
  @ApiStandardResponse()
  socialLogin(@Body() dto: SocialLoginDto, @Req() req: any) {
    return this.authService.socialLogin(dto, {
      ipAddress: req?.ip,
      userAgent: req?.headers?.['user-agent'],
    });
  }

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('verify/request')
  @ApiOperation({ summary: 'Request a verification code (OTP)' })
  @ApiStandardResponse()
  sendVerification(@Body() dto: SendOtpDto) {
    return this.authService.requestVerification(dto);
  }

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('verify/confirm')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Confirm verification code (OTP)' })
  @ApiStandardResponse()
  confirmVerification(@Body() dto: VerifyOtpDto) {
    return this.authService.verifyContact(dto);
  }

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('vendor-member/activate/request')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary: 'Send email verification code to an invited store team member',
  })
  @ApiStandardResponse()
  requestVendorMemberActivation(
    @Body() dto: RequestVendorMemberActivationDto,
  ) {
    return this.authService.requestVendorMemberActivation(dto);
  }

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('vendor-member/activate/complete')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary:
      'Verify OTP and activate an invited store team member account with name & password',
  })
  @ApiStandardResponse()
  completeVendorMemberActivation(
    @Body() dto: CompleteVendorMemberActivationDto,
    @Req() req: any,
  ) {
    return this.authService.completeVendorMemberActivation(dto, {
      ipAddress: req?.ip,
      userAgent: req?.headers?.['user-agent'],
    });
  }

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('password/forgot')
  @ApiOperation({ summary: 'Request password reset' })
  @ApiStandardResponse()
  forgotPassword(@Body() dto: ForgotPasswordDto) {
    return this.authService.forgotPassword(dto);
  }

  @Guest()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post('password/reset')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Reset password using code' })
  @ApiStandardResponse()
  resetPassword(@Body() dto: ResetPasswordDto) {
    return this.authService.resetPassword(dto);
  }

  @Public()
  @UseGuards(AuthGuard('jwt-refresh'))
  @Throttle({
    short: { limit: 5, ttl: 60000 },
    medium: { limit: 20, ttl: 300000 },
  })
  @Post('refresh')
  @HttpCode(HttpStatus.OK)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Refresh access tokens' })
  @ApiStandardResponse()
  refreshTokens(
    @Req()
    req: {
      user: { payload: JwtRefreshPayload; rawRefreshToken: string };
      ip?: string;
      headers?: Record<string, any>;
    },
  ) {
    const { payload, rawRefreshToken } = req.user;
    return this.authService.refreshTokens(payload, rawRefreshToken, {
      ipAddress: req?.ip,
      userAgent: req?.headers?.['user-agent'],
    });
  }

  @Throttle({
    short: { limit: 5, ttl: 60000 },
  })
  @Delete('social/unlink/:provider')
  @HttpCode(HttpStatus.OK)
  @ApiBearerAuth()
  @ApiOperation({
    summary: 'Unlink a Google/Apple account from the current user',
  })
  @ApiStandardResponse()
  unlinkSocialAccount(
    @CurrentUser('sub') userId: string,
    @Param('provider') provider: string,
  ) {
    return this.authService.unlinkSocialAccount(userId, provider);
  }

  @Throttle({
    short: { limit: 5, ttl: 60000 },
  })
  @Post('social/link')
  @HttpCode(HttpStatus.OK)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Link a Google/Apple account to the current user' })
  @ApiStandardResponse()
  linkSocialAccount(
    @CurrentUser('sub') userId: string,
    @Body() dto: SocialLoginDto,
  ) {
    return this.authService.linkSocialAccount(userId, dto);
  }

  @UnverifiedAllowed()
  @Throttle({
    short: { limit: 5, ttl: 60000 },
  })
  @Post('logout')
  @HttpCode(HttpStatus.OK)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Logout from current session' })
  @ApiStandardResponse()
  logout(@CurrentUser() user: JwtAccessPayload, @Body() dto: LogoutDto) {
    return this.authService.logout(user.sub, user.sid, dto);
  }

  @UnverifiedAllowed()
  @Throttle({
    short: { limit: 3, ttl: 60000 },
  })
  @Post('logout-all')
  @HttpCode(HttpStatus.OK)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'Logout from all sessions' })
  @ApiStandardResponse()
  logoutAll(@CurrentUser('sub') userId: string) {
    return this.authService.logoutAll(userId);
  }
}
