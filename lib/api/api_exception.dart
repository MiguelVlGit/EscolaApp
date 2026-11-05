class ApiException implements Exception {
  final String message;

  const ApiException(this.message);

  @override
  String toString() => message;
}

/// The token was rejected by the API, so the user has to log in again.
class SessionExpiredException extends ApiException {
  const SessionExpiredException()
      : super('Sua sessão expirou. Entre novamente.');
}
