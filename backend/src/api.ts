import { NestFactory } from '@nestjs/core';
import { ApiModule } from './api.module';
import { WINSTON_MODULE_NEST_PROVIDER } from 'nest-winston';
import { Logger, ValidationPipe, BadRequestException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { NestExpressApplication } from '@nestjs/platform-express';
import helmet from 'helmet';
import { DocumentBuilder, SwaggerModule } from '@nestjs/swagger';
import { isSwaggerEnabled } from './common/config/env.validation';

async function bootstrap() {
  const app = await NestFactory.create<NestExpressApplication>(ApiModule);

  app.useLogger(app.get(WINSTON_MODULE_NEST_PROVIDER));

  app.useGlobalPipes(
    new ValidationPipe({
      whitelist: true,
      transform: true,
      exceptionFactory: (errors) => {
        const result: Record<string, string[]> = {};
        const collect = (
          items: typeof errors,
          parentPath = '',
        ): void => {
          items.forEach((error) => {
            const path = parentPath
              ? `${parentPath}.${error.property}`
              : error.property;
            if (error.constraints) {
              result[path] = Object.values(error.constraints);
            }
            if (error.children && error.children.length > 0) {
              collect(error.children, path);
            }
          });
        };
        collect(errors);
        return new BadRequestException({ message: result });
      },
    }),
  );

  app.enableCors();

  app.enableShutdownHooks();

  const configService = app.get(ConfigService);

  app.use(
    helmet({
      crossOriginResourcePolicy: false,
      contentSecurityPolicy: false,
      hidePoweredBy: true,
      xssFilter: true,
    }),
  );

  app.set('trust proxy', 1);

  const swaggerEnabled = isSwaggerEnabled(
    configService.get<string>('NODE_ENV') ?? process.env.NODE_ENV,
    configService.get<string>('ENABLE_SWAGGER') ?? process.env.ENABLE_SWAGGER,
  );
  if (swaggerEnabled) {
    const config = new DocumentBuilder()
      .setTitle('OtlobEgy API')
      .setDescription('The OtlobEgy API documentation')
      .setVersion('1.0')
      .addBearerAuth()
      .build();
    const document = SwaggerModule.createDocument(app, config);
    SwaggerModule.setup('docs', app, document);
  }

  const port = configService.get<number>('API_PORT') ?? 3000;
  await app.listen(port);
  const logger = new Logger('Bootstrap');
  logger.log(`🚀 Server is running on port ${port}`);
  logger.log(`📝 Swagger documentation ${swaggerEnabled ? 'On' : 'Off'}`);
}

void bootstrap().catch((err) => {
  const logger = new Logger('Bootstrap');
  logger.error('API failed to start:', err);
  process.exit(1);
});
