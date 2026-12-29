import 'package:food_tracker/core/services/ai/ai_error_mapper.dart';

/// Canonical machine-readable reasons why inference switched to a fallback model.
class AiFallbackReason {
  const AiFallbackReason._();

  static const String quotaExhausted = 'quota_exhausted';
  static const String rateLimited = 'rate_limited';
  static const String timeout = 'timeout';
  static const String networkError = 'network_error';
  static const String serviceUnavailable = 'service_unavailable';
  static const String parseError = 'parse_error';
  static const String emptyResponse = 'empty_response';
  static const String unavailable = 'unavailable';

  /// Classifies a primary-model failure into a stable fallback reason code.
  static String classify(Object? error) {
    if (error == null) return unavailable;
    if (error is FormatException) return parseError;

    switch (AiErrorMapper.classify(error)) {
      case AiErrorKind.quotaExhausted:
      case AiErrorKind.maxTokens:
        return quotaExhausted;
      case AiErrorKind.rateLimited:
        return rateLimited;
      case AiErrorKind.timeout:
        return timeout;
      case AiErrorKind.network:
        return networkError;
      case AiErrorKind.emptyResponse:
        return emptyResponse;
      case AiErrorKind.safetyBlocked:
      case AiErrorKind.unsupportedAudio:
      case AiErrorKind.auth:
      case AiErrorKind.unknown:
        break;
    }

    final lower = error.toString().toLowerCase();
    if (lower.contains('formatexception') ||
        lower.contains('unexpected character') ||
        lower.contains('syntaxerror') ||
        lower.contains('no se pudieron extraer alimentos')) {
      return parseError;
    }
    if (lower.contains('500') ||
        lower.contains('502') ||
        lower.contains('503') ||
        lower.contains('504') ||
        lower.contains('bad gateway') ||
        lower.contains('gateway timeout') ||
        lower.contains('unavailable') ||
        lower.contains('overloaded')) {
      return serviceUnavailable;
    }
    return unavailable;
  }

  /// Formats a fallback reason code into a short localized ES/EN phrase.
  static String? formatForDisplay(String? rawReason, {required bool isEn}) {
    final trimmed = rawReason?.trim().toLowerCase();
    if (trimmed == null || trimmed.isEmpty) return null;

    switch (trimmed) {
      case quotaExhausted:
        return isEn
            ? 'Quota or token limit reached.'
            : 'Cuota o límite de tokens alcanzado.';
      case rateLimited:
        return isEn
            ? 'Temporary request limit reached.'
            : 'Límite temporal de solicitudes.';
      case timeout:
        return isEn
            ? 'Primary model timed out.'
            : 'El modelo principal tardó demasiado.';
      case networkError:
        return isEn
            ? 'Temporary connection error.'
            : 'Error temporal de conexión.';
      case serviceUnavailable:
        return isEn
            ? 'Primary model temporarily unavailable.'
            : 'Modelo principal no disponible.';
      case parseError:
        return isEn
            ? 'Invalid response from primary model.'
            : 'Respuesta inválida del modelo principal.';
      case emptyResponse:
        return isEn
            ? 'Empty response from primary model.'
            : 'Respuesta vacía del modelo principal.';
      case unavailable:
        return isEn
            ? 'Primary model unavailable.'
            : 'Modelo principal no disponible.';
      default:
        return null;
    }
  }
}
