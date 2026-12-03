import {
  Controller,
  Get,
  Post,
  Body,
  Param,
  Query,
  HttpCode,
  HttpStatus,
  Delete,
  Patch,
} from '@nestjs/common';
import { ApiTags, ApiBearerAuth, ApiOperation } from '@nestjs/swagger';
import { DriverShiftsService } from './driver-shifts.service';
import { CurrentUser } from 'src/common/decorators/current-user.decorator';
import type { JwtAccessPayload } from '../../common/interfaces/jwt-payload.interface';
import { Roles } from 'src/common/decorators/roles.decorator';
import { RequirePermissions } from 'src/common/decorators/permissions.decorator';
import { Role, Permission } from '@prisma/client';
import { ApiStandardResponse } from '../../common/decorators/api-response.decorator';
import { DriverShiftResponseDto } from '../../common/dto/response-models.dto';

import {
  GenerateShiftPoolsDto,
  BookWeeklyShiftsDto,
  BookOvertimeShiftDto,
  QueryShiftPoolsDto,
  AdminAssignShiftDto,
  AdminBulkAssignShiftsDto,
  AdminBulkRemoveShiftsDto,
  AdminBookWeeklyShiftsDto,
  JoinWaitlistDto,
  ExcuseDriverShiftDto,
} from './dto/driver-shifts.dto';

@ApiTags('Driver Shifts')
@ApiBearerAuth()
@Controller('driver-shifts')
export class DriverShiftsController {
  constructor(private readonly shiftsService: DriverShiftsService) {}

  // ═══════════════════════════════════════════════════════════════════════════
  // ADMIN ENDPOINTS
  // ═══════════════════════════════════════════════════════════════════════════

  @ApiStandardResponse()
  @Post('admin/pools')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @ApiOperation({ summary: '[Admin] Generate shift pools for a date range' })
  generateShiftPools(
    @CurrentUser() actor: JwtAccessPayload,
    @Body() dto: GenerateShiftPoolsDto,
  ) {
    return this.shiftsService.generateShiftPools(dto, actor);
  }

  @ApiStandardResponse()
  @Get('admin/pools')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @ApiOperation({ summary: '[Admin] Get shift pools' })
  getShiftPools(
    @CurrentUser() actor: JwtAccessPayload,
    @Query() dto: QueryShiftPoolsDto,
  ) {
    return this.shiftsService.getShiftPools(dto, actor);
  }

  @ApiStandardResponse()
  @Delete('admin/pools/:poolId')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @ApiOperation({ summary: '[Admin] Terminate/Delete a shift pool' })
  terminateShiftPool(
    @CurrentUser() actor: JwtAccessPayload,
    @Param('poolId') poolId: string,
  ) {
    return this.shiftsService.terminateShiftPool(poolId, actor);
  }

  @ApiStandardResponse()
  @Post('admin/assign')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @ApiOperation({ summary: '[Admin] Force-assign a driver to a shift pool' })
  adminAssignShift(
    @CurrentUser() actor: JwtAccessPayload,
    @Body() dto: AdminAssignShiftDto,
  ) {
    return this.shiftsService.adminAssignShift(dto, actor);
  }

  @ApiStandardResponse()
  @Post('admin/assign-bulk')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary: '[Admin] Assign a driver to a generated group of shift pools',
  })
  adminAssignShiftBulk(
    @CurrentUser() actor: JwtAccessPayload,
    @Body() dto: AdminBulkAssignShiftsDto,
  ) {
    return this.shiftsService.adminAssignShiftBulk(dto, actor);
  }

  @ApiStandardResponse()
  @Post('admin/remove-bulk')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary: '[Admin] Remove a driver from a generated group of shift pools',
  })
  adminRemoveDriverBulk(
    @CurrentUser() actor: JwtAccessPayload,
    @Body() dto: AdminBulkRemoveShiftsDto,
  ) {
    return this.shiftsService.adminRemoveDriverBulk(dto, actor);
  }

  @ApiStandardResponse()
  @Post('admin/book-week')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary: '[Admin] Book a full weekly shift schedule for a driver',
  })
  adminBookWeeklyShifts(
    @CurrentUser() actor: JwtAccessPayload,
    @Body() dto: AdminBookWeeklyShiftsDto,
  ) {
    return this.shiftsService.adminBookWeeklyShifts(dto, actor);
  }

  @ApiStandardResponse()
  @Get('admin/pools/:poolId/waitlist')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @ApiOperation({ summary: '[Admin] Get a pool waitlist (FIFO order)' })
  getPoolWaitlist(
    @CurrentUser() actor: JwtAccessPayload,
    @Param('poolId') poolId: string,
  ) {
    return this.shiftsService.getPoolWaitlist(poolId, actor);
  }

  @ApiStandardResponse()
  @Delete('admin/shifts/:shiftId')
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @ApiOperation({ summary: '[Admin] Remove a driver from a shift' })
  removeDriverFromShift(
    @CurrentUser() actor: JwtAccessPayload,
    @Param('shiftId') shiftId: string,
  ) {
    return this.shiftsService.removeDriverFromShift(shiftId, actor);
  }

  @ApiStandardResponse(DriverShiftResponseDto)
  @Patch('admin/shifts/:shiftId/excuse')
  @Roles(Role.SUPER_ADMIN, Role.ADMIN)
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @ApiOperation({
    summary:
      '[Admin] Mark or unmark a driver shift as excused for weekly ranking',
  })
  excuseShift(
    @CurrentUser() actor: JwtAccessPayload,
    @Param('shiftId') shiftId: string,
    @Body() dto: ExcuseDriverShiftDto,
  ) {
    return this.shiftsService.excuseShift(shiftId, actor, dto);
  }

  @ApiStandardResponse()
  @Delete('admin/pools/:poolId/drivers')
  @Roles(Role.SUPER_ADMIN, Role.ADMIN)
  @RequirePermissions(Permission.MANAGE_DRIVERS)
  @ApiOperation({
    summary: '[Admin] Remove all drivers from a shift pool (keep the pool)',
  })
  removeAllDriversFromPool(@Param('poolId') poolId: string) {
    return this.shiftsService.removeAllDriversFromPool(poolId);
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DRIVER APP ENDPOINTS
  // ═══════════════════════════════════════════════════════════════════════════

  @ApiStandardResponse()
  @Get('available')
  @Roles(Role.DRIVER)
  @ApiOperation({ summary: 'Get available shift pools for booking' })
  getAvailablePools(@Query('zoneId') zoneId?: string) {
    return this.shiftsService.getAvailablePools(zoneId);
  }

  @ApiStandardResponse()
  @Post('book-week')
  @Roles(Role.DRIVER)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Book 6 shifts for the week' })
  bookWeeklyShifts(
    @CurrentUser('sub') userId: string,
    @Body() dto: BookWeeklyShiftsDto,
  ) {
    return this.shiftsService.bookWeeklyShifts(userId, dto);
  }

  @ApiStandardResponse()
  @Post('book-overtime')
  @Roles(Role.DRIVER)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Book a single extra shift' })
  bookOvertimeShift(
    @CurrentUser('sub') userId: string,
    @Body() dto: BookOvertimeShiftDto,
  ) {
    return this.shiftsService.bookOvertimeShift(userId, dto);
  }

  @ApiStandardResponse()
  @Post(':shiftId/swap')
  @Roles(Role.DRIVER)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Offer a shift to the swap board' })
  offerSwap(
    @CurrentUser('sub') userId: string,
    @Param('shiftId') shiftId: string,
  ) {
    return this.shiftsService.offerSwap(userId, shiftId);
  }

  @ApiStandardResponse()
  @Get('swap-board')
  @Roles(Role.DRIVER)
  @ApiOperation({ summary: 'View available swaps from other drivers' })
  getSwapBoard(@CurrentUser('sub') userId: string) {
    return this.shiftsService.getSwapBoard(userId);
  }

  @ApiStandardResponse()
  @Post('swap/:swapId/accept')
  @Roles(Role.DRIVER)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: "Claim someone else's shift from the swap board" })
  acceptSwap(
    @CurrentUser('sub') userId: string,
    @Param('swapId') swapId: string,
  ) {
    return this.shiftsService.acceptSwap(userId, swapId);
  }

  @ApiStandardResponse()
  @Post('waitlist')
  @Roles(Role.DRIVER)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Join the waitlist of a full shift pool' })
  joinWaitlist(
    @CurrentUser('sub') userId: string,
    @Body() dto: JoinWaitlistDto,
  ) {
    return this.shiftsService.joinWaitlist(userId, dto.shiftPoolId);
  }

  @ApiStandardResponse()
  @Delete('waitlist/:poolId')
  @Roles(Role.DRIVER)
  @ApiOperation({ summary: 'Leave the waitlist of a shift pool' })
  leaveWaitlist(
    @CurrentUser('sub') userId: string,
    @Param('poolId') poolId: string,
  ) {
    return this.shiftsService.leaveWaitlist(userId, poolId);
  }
}
