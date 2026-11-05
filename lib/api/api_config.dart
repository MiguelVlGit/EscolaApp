class ApiConfig {
  ApiConfig._();

  /// Override with `--dart-define=API_URL=http://localhost:8000` to point the
  /// app at another server.
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://177.44.248.76:8000',
  );
}
