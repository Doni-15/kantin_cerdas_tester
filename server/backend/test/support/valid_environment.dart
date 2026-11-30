Map<String, String> validEnvironment({
  Map<String, String> overrides = const {},
}) {
  return {
    // A. Application
    'APP_NAME': 'Kantin Cerdas API',
    'APP_ENV': 'development',
    'APP_DEBUG': 'true',
    'APP_TIMEZONE': 'Asia/Jakarta',
    'APP_LOCALE': 'id_ID',
    'APP_VERSION': '1.0.0',

    // B. HTTP Server
    'SERVER_HOST': '0.0.0.0',
    'SERVER_PORT': '8080',
    'API_PREFIX': '/v1',

    // C. Supabase
    'SUPABASE_PROJECT_REF': 'exampleprojectref001',
    'SUPABASE_URL': 'https://exampleprojectref001.supabase.co',
    'SUPABASE_PUBLISHABLE_KEY': 'sb_publishable_test',
    'SUPABASE_SECRET_KEY': 'sb_secret_test',

    // D. Authentication
    'AUTH_JWKS_URL':
        'https://exampleprojectref001.supabase.co/auth/v1/.well-known/jwks.json',
    'AUTH_JWT_ISSUER': 'https://exampleprojectref001.supabase.co/auth/v1',
    'AUTH_JWT_AUDIENCE': 'authenticated',
    'AUTH_JWT_ALLOWED_ALGORITHMS': 'ES256',

    // E. Security
    'SECURITY_ALLOWED_HOSTS': '*',
    'SECURITY_ENABLE_SECURITY_HEADERS': 'true',

    // F. CORS
    'CORS_ENABLED': 'true',
    'CORS_ALLOWED_ORIGINS': '*',
    'CORS_ALLOWED_METHODS': 'GET,POST,PUT,PATCH,DELETE,OPTIONS',
    'CORS_ALLOWED_HEADERS':
        'Origin,Content-Type,Accept,Authorization,Idempotency-Key',
    'CORS_ALLOW_CREDENTIALS': 'false',

    // G. Rate Limiting
    'RATE_LIMIT_ENABLED': 'true',

    // H. Storage
    'STORAGE_BUCKET_NAME': 'kantin-media',
    'STORAGE_PUBLIC_BASE_URL':
        'https://exampleprojectref001.supabase.co/storage/v1/object/public/kantin-media',

    // I. Logging
    'LOG_LEVEL': 'info',
    'LOG_FORMAT': 'text',
    'LOG_REQUEST_ENABLED': 'true',
    'LOG_INCLUDE_STACK_TRACE': 'false',

    ...overrides,
  };
}
