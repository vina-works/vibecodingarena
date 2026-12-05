enum AppErrorCode {
  validation,
  unauthenticated,
  forbidden,
  notFound,
  conflict,
  unexpected,
}

/// Erreur attendue, affichable à l'utilisateur. Le [message] est en français.
class AppError {
  const AppError(this.code, this.message);

  final AppErrorCode code;
  final String message;

  @override
  String toString() => 'AppError(${code.name}): $message';
}
