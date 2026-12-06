import { isSwaggerEnabled } from './env.validation';

describe('isSwaggerEnabled', () => {
  it('disables Swagger automatically in production unless ENABLE_SWAGGER=true', () => {
    expect(isSwaggerEnabled('production', undefined)).toBe(false);
    expect(isSwaggerEnabled('production', '')).toBe(false);
    expect(isSwaggerEnabled('production', 'false')).toBe(false);
    expect(isSwaggerEnabled('production', 'true')).toBe(true);
  });

  it('enables Swagger in development and test unless explicitly set to false', () => {
    expect(isSwaggerEnabled('development', undefined)).toBe(true);
    expect(isSwaggerEnabled('test', undefined)).toBe(true);
    expect(isSwaggerEnabled('development', 'false')).toBe(false);
  });
});
