import {
  Body,
  Controller,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  Patch,
  Post,
  Query,
} from '@nestjs/common';
import { ApiBearerAuth, ApiOperation, ApiTags } from '@nestjs/swagger';
import { Throttle } from '@nestjs/throttler';
import { Role } from '@prisma/client';
import {
  ApiArrayResponse,
  ApiStandardResponse,
} from '../../../common/decorators/api-response.decorator';
import { CurrentUser } from '../../../common/decorators/current-user.decorator';
import { Roles } from '../../../common/decorators/roles.decorator';
import type { JwtAccessPayload } from '../../../common/interfaces/jwt-payload.interface';
import {
  CreatePartnerRequestDto,
  PaginatedPartnerRequestsResponseDto,
  PartnerRequestItemDto,
  QueryPartnerRequestsDto,
  UpdatePartnerRequestStatusDto,
} from './dto/partner-request.dto';
import { PartnerRequestsService } from './partner-requests.service';

@ApiTags('Partner Requests')
@ApiBearerAuth()
@Controller('partner-requests')
export class PartnerRequestsController {
  constructor(private readonly service: PartnerRequestsService) {}

  @ApiStandardResponse(PartnerRequestItemDto)
  @Throttle({
    short: { limit: 3, ttl: 60000 },
    medium: { limit: 10, ttl: 300000 },
  })
  @Post()
  @Roles(Role.CUSTOMER, Role.SUPER_ADMIN)
  @ApiOperation({
    summary:
      'Submit a Register as a Partner request (auto-notifies all Super Admins)',
  })
  create(
    @CurrentUser() actor: JwtAccessPayload,
    @Body() dto: CreatePartnerRequestDto,
  ) {
    return this.service.create(actor, dto);
  }

  @ApiArrayResponse(PartnerRequestItemDto)
  @Get('me')
  @Roles(Role.CUSTOMER, Role.SUPER_ADMIN)
  @ApiOperation({ summary: 'List my submitted partner registration requests' })
  listMine(@CurrentUser() actor: JwtAccessPayload) {
    return this.service.listMine(actor);
  }

  @ApiStandardResponse(PaginatedPartnerRequestsResponseDto)
  @Get()
  @Roles(Role.SUPER_ADMIN)
  @ApiOperation({
    summary: '[Super Admin] List all partner registration requests',
  })
  findAll(@Query() query: QueryPartnerRequestsDto) {
    return this.service.findAll(query);
  }

  @ApiStandardResponse(PartnerRequestItemDto)
  @Get(':id')
  @Roles(Role.SUPER_ADMIN)
  @ApiOperation({
    summary: '[Super Admin] Get details of a partner registration request',
  })
  findOne(@Param('id') id: string) {
    return this.service.findOne(id);
  }

  @ApiStandardResponse(PartnerRequestItemDto)
  @Patch(':id/status')
  @Roles(Role.SUPER_ADMIN)
  @HttpCode(HttpStatus.OK)
  @ApiOperation({
    summary:
      '[Super Admin] Update partner registration request status (CONTACTED / APPROVED / REJECTED)',
  })
  updateStatus(
    @CurrentUser() actor: JwtAccessPayload,
    @Param('id') id: string,
    @Body() dto: UpdatePartnerRequestStatusDto,
  ) {
    return this.service.updateStatus(actor, id, dto);
  }
}
