import 'dart:async';
import 'dart:io';
import 'package:food_tracker/core/errors/gemini_api_exception.dart';
import 'package:food_tracker/core/services/ai/ai_error_mapper.dart';

/// Canonical fail-open reason codes and localized plain-language formatter
/// for Gemini Decisions 2 (`POST /v1beta/decisions`).
class DecisionGateReason {
  const DecisionGateReason._();

  static const String missingApiKey = 'missing_api_key';
  static const String timeout = 'timeout';
  static const String networkError = 'network_error';
  static const String authError = 'auth_error';
  static const String quotaExhausted = 'quota_exhausted';
  static const String rateLimited = 'rate_limited';
  static const String invalidRequest = 'invalid_request';
  static const String serviceUnavailable = 'service_unavailable';
  static const String blocked = 'blocked';
  static const String emptyResponse = 'empty_response';
  static const String parseError = 'parse_error';
  static const String unavailable = 'unavailable';

  /// Classifies a low-level exception into a stable machine-readable reason code.
  static String classifyError(Object error) {
    if (error is TimeoutException) return timeout;
    if (error is SocketException ||
        error is HandshakeException ||
        error is HttpException) {
      return networkError;
    }
    if (error is GeminiApiException) {
      final status = error.statusCode;
      if (status == 402 || AiErrorMapper.isQuotaOrTokenError(error)) {
        return quotaExhausted;
      }
      if (status == 400) return invalidRequest;
      if (status == 401 || status == 403) return authError;
      if (status == 408) return timeout;
      if (status == 429) return rateLimited;
      if (status >= 500) return serviceUnavailable;
      return _classifyMessage(error.message.toLowerCase());
    }
    return _classifyMessage(error.toString().toLowerCase());
  }

  static String _classifyMessage(String lower) {
    if (lower.contains('timeout') || lower.contains('timed out')) return timeout;
    if (AiErrorMapper.isQuotaOrTokenError(lower)) return quotaExhausted;
    if (lower.contains('unknown parameter') ||
        lower.contains('invalid_request') ||
        lower.contains('invalid_argument') ||
        lower.contains('(400)') ||
        lower.contains(' 400')) {
      return invalidRequest;
    }
    if (lower.contains('api key') ||
        lower.contains('permission_denied') ||
        lower.contains('unauthorized') ||
        lower.contains('unauthenticated') ||
        lower.contains('401') ||
        lower.contains('403')) {
      return authError;
    }
    if (lower.contains('429') ||
        lower.contains('rate limit') ||
        lower.contains('quota') ||
        lower.contains('resource_exhausted')) {
      return rateLimited;
    }
    if (lower.contains('socket') ||
        lower.contains('network') ||
        lower.contains('clientexception') ||
        lower.contains('unreachable') ||
        lower.contains('lookup')) {
      return networkError;
    }
    if (lower.contains('500') ||
        lower.contains('502') ||
        lower.contains('503') ||
        lower.contains('504') ||
        lower.contains('overloaded')) {
      return serviceUnavailable;
    }
    return unavailable;
  }

  /// Formats canonical reason codes or legacy raw SQLite error strings into a
  /// single concise ES/EN sentence without leaking JSON or exception names.
  static String? formatForDisplay(String? rawReason, {required bool isEn}) {
    final trimmed = rawReason?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;

    final code = _resolveCodeFromText(trimmed.toLowerCase());
    if (code != null) return _messageForCode(code, isEn: isEn);

    return trimmed.length > 120 ? '${trimmed.substring(0, 120)}…' : trimmed;
  }

  static String? _resolveCodeFromText(String lower) {
    switch (lower) {
      case missingApiKey:
        return missingApiKey;
      case timeout:
        return timeout;
      case networkError:
        return networkError;
      case authError:
        return authError;
      case quotaExhausted:
        return quotaExhausted;
      case rateLimited:
        return rateLimited;
      case invalidRequest:
        return invalidRequest;
      case serviceUnavailable:
        return serviceUnavailable;
      case blocked:
        return blocked;
      case emptyResponse:
        return emptyResponse;
      case parseError:
        return parseError;
      case unavailable:
        return unavailable;
    }
    if (lower.contains('timeout') ||
        lower.contains('tiempo de evaluación') ||
        lower.contains('excedido')) {
      return timeout;
    }
    if (lower.contains('api key') &&
        (lower.contains('no configurada') ||
            lower.contains('ausente') ||
            lower.contains('missing'))) {
      return missingApiKey;
    }
    if (lower.contains('unknown parameter') ||
        lower.contains('invalid_request') ||
        lower.contains('invalid_argument') ||
        lower.contains('(400)') ||
        lower.contains('status 400')) {
      return invalidRequest;
    }
    if (lower.contains('api key') ||
        lower.contains('permission_denied') ||
        lower.contains('unauthorized') ||
        lower.contains('401') ||
        lower.contains('403')) {
      return authError;
    }
    if (AiErrorMapper.isQuotaOrTokenError(lower)) {
      return quotaExhausted;
    }
    if (lower.contains('429') ||
        lower.contains('rate limit') ||
        lower.contains('quota') ||
        lower.contains('resource_exhausted')) {
      return rateLimited;
    }
    if (lower.contains('network') ||
        lower.contains('socket') ||
        lower.contains('clientexception') ||
        lower.contains('sin conexión') ||
        lower.contains('unreachable')) {
      return networkError;
    }
    if (lower.contains('blocked') ||
        lower.contains('safety') ||
        lower.contains('prompt_feedback')) {
      return blocked;
    }
    if (lower.contains('respuesta de decisión vacía') ||
        lower.contains('empty response')) {
      return emptyResponse;
    }
    if (lower.contains('respuesta de decisión no interpretable') ||
        lower.contains('parse error')) {
      return parseError;
    }
    if (lower.contains('500') ||
        lower.contains('502') ||
        lower.contains('503') ||
        lower.contains('504') ||
        lower.contains('service unavailable') ||
        lower.contains('overloaded')) {
      return serviceUnavailable;
    }
    if (lower.contains('exception') ||
        lower.contains('{') ||
        lower.contains('}') ||
        lower.contains('http ') ||
        lower.contains('status') ||
        lower.contains('error:')) {
      return unavailable;
    }
    return null;
  }

  static String _messageForCode(String code, {required bool isEn}) {
    switch (code) {
      case missingApiKey:
        return isEn
            ? 'Set your Gemini API key in Settings.'
            : 'Falta configurar tu clave de Gemini en Ajustes.';
      case timeout:
        return isEn
            ? 'Quick pre-check timed out.'
            : 'La evaluación rápida tardó demasiado.';
      case networkError:
        return isEn
            ? 'No connection during quick pre-check.'
            : 'Sin conexión durante la evaluación rápida.';
      case authError:
        return isEn
            ? 'Invalid or unauthorized Gemini API key.'
            : 'Clave de Gemini inválida o sin permisos.';
      case quotaExhausted:
        return isEn
            ? 'Gemini quota or tokens exhausted.'
            : 'Cuota o tokens de Gemini agotados.';
      case rateLimited:
        return isEn
            ? 'Temporary request limit reached.'
            : 'Límite temporal de solicitudes alcanzado.';
      case invalidRequest:
        return isEn
            ? 'Quick pre-check could not process this photo.'
            : 'La evaluación rápida no pudo procesar esta foto.';
      case serviceUnavailable:
        return isEn
            ? 'Quick pre-check service temporarily unavailable.'
            : 'Servicio de evaluación temporalmente no disponible.';
      case blocked:
        return isEn
            ? 'Image filtered by safety checks.'
            : 'Imagen filtrada por políticas de seguridad.';
      case emptyResponse:
      case parseError:
      case unavailable:
      default:
        return isEn
            ? 'Quick pre-check unavailable for this attempt.'
            : 'Evaluación rápida no disponible en este intento.';
    }
  }
}
