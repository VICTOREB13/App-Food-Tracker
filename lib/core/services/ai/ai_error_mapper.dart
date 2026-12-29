import 'dart:async';
import 'dart:io';
import 'package:food_tracker/core/errors/gemini_api_exception.dart';

/// Semantic classification of low-level AI and network errors.
enum AiErrorKind {
  quotaExhausted,
  rateLimited,
  maxTokens,
  safetyBlocked,
  emptyResponse,
  unsupportedAudio,
  auth,
  timeout,
  network,
  unknown,
}

/// Maps low-level AI/network exceptions to concise, localized ES/EN messages.
class AiErrorMapper {
  static final RegExp _exceptionPrefix =
      RegExp(r'^(?:exception:\s*)+', caseSensitive: false);
  static final RegExp _http402 = RegExp(r'\b402\b');
  static final RegExp _http429 = RegExp(r'\b429\b');
  static final RegExp _http401Or403 = RegExp(r'\b(?:401|403)\b');
  static final RegExp _creditOrBalance = RegExp(r'\b(?:credits?|balance)\b');
  static final RegExp _limitZero = RegExp(r'\blimit\s*:\s*0\b');
  static final RegExp _finishReasonLength =
      RegExp(r'finish_?reason\s*[:=]\s*"?length"?');

  static String _stripExceptionPrefix(String raw) =>
      raw.trim().replaceFirst(_exceptionPrefix, '').trim();

  static bool _isAlreadyMappedMessage(String text) {
    final s = text.toLowerCase();
    return s.startsWith('se perdió') ||
        s.startsWith('tu api key') ||
        s.startsWith('has alcanzado') ||
        s.startsWith('límite temporal de solicitudes') ||
        s.startsWith('te has quedado sin cuota') ||
        (s.startsWith('la respuesta de ') && s.contains('límite de tokens')) ||
        s.startsWith('la ia no') ||
        s.startsWith('ocurrió') ||
        s.startsWith('el tiempo') ||
        s.startsWith('you have run out of quota') ||
        s.startsWith('temporary request limit reached') ||
        (s.startsWith('the response from ') && s.contains('hit the token limit')) ||
        s.startsWith('the ai could not') ||
        (s.startsWith('your ') && s.contains('api key is invalid')) ||
        s.startsWith('analysis timed out') ||
        s.startsWith('internet connection was lost') ||
        s.contains('no admite entrada de audio') ||
        s.contains('does not support audio input') ||
        s.startsWith('an error occurred while analyzing');
  }

  static bool _matchesQuotaExhausted(String s) =>
      _http402.hasMatch(s) ||
      s.contains('payment_required') ||
      s.contains('insufficient_quota') ||
      s.contains('insufficient credits') ||
      _creditOrBalance.hasMatch(s) ||
      s.contains('billing') ||
      s.contains('daily quota') ||
      s.contains('quota exceeded for metric') ||
      s.contains('per day') ||
      s.contains('per_day') ||
      _limitZero.hasMatch(s) ||
      s.contains('sin cuota o tokens') ||
      s.contains('out of quota or available tokens') ||
      s.contains('cuota o tokens de gemini agotados') ||
      s.contains('quota or tokens exhausted');

  static bool _matchesMaxTokens(String s) =>
      s.contains('max_tokens') ||
      _finishReasonLength.hasMatch(s) ||
      s.contains('context_length_exceeded') ||
      s.contains('token limit') ||
      s.contains('tokens exhausted') ||
      s.contains('output exhausted') ||
      s.contains('límite de tokens') ||
      s.contains('limite de tokens') ||
      s.contains('hit the token limit');

  static bool _matchesSafety(String s) =>
      s.contains('safety') ||
      s.contains('recitation') ||
      s.contains('prohibited_content') ||
      s.contains('content_filter') ||
      s.contains('filtros de seguridad') ||
      s.contains('safety filters') ||
      s.contains('blocked');

  static bool _matchesEmpty(String s) =>
      s.contains('vacía') ||
      s.contains('empty') ||
      s.contains('no logr') ||
      s.contains('could not identify food');

  static bool _matchesUnsupportedAudio(String s) =>
      s.contains('input_audio') ||
      s.contains('unsupported_media_type') ||
      s.contains('does not support audio') ||
      s.contains('no admite entrada de audio') ||
      (s.contains('audio') &&
          (s.contains('not support') ||
              s.contains('unsupported') ||
              s.contains('modalit') ||
              s.contains('no soport') ||
              s.contains('no admite')));

  static bool _matchesAuth(String s) =>
      s.contains('api key') ||
      s.contains('permission_denied') ||
      s.contains('unauthenticated') ||
      s.contains('unauthorized') ||
      _http401Or403.hasMatch(s);

  static bool _matchesRateLimited(String s) =>
      _http429.hasMatch(s) ||
      s.contains('rate limit') ||
      s.contains('too many requests') ||
      s.contains('resource_exhausted') ||
      s.contains('límite temporal de solicitudes') ||
      s.contains('temporary request limit');

  static bool _matchesTimeout(String s) =>
      s.contains('timeout') ||
      s.contains('timed out') ||
      s.contains('tiempo de espera') ||
      s.contains('analysis timed out');

  static bool _matchesNetwork(String s) =>
      s.contains('socket') ||
      s.contains('clientexception') ||
      s.contains('handshake') ||
      s.contains('httpexception') ||
      s.contains('unreachable') ||
      s.contains('lookup') ||
      s.contains('connection closed') ||
      s.contains('connection reset') ||
      s.contains('broken pipe') ||
      s.contains('se perdió la conexión') ||
      s.contains('connection was lost');

  /// Classifies [error] into a stable [AiErrorKind] value.
  static AiErrorKind classify(Object? error) {
    if (error == null) return AiErrorKind.unknown;
    if (error is TimeoutException) return AiErrorKind.timeout;
    if (error is SocketException ||
        error is HttpException ||
        error is HandshakeException) {
      return AiErrorKind.network;
    }

    if (error is UnsupportedError) return AiErrorKind.unsupportedAudio;
    if (error is GeminiApiException) {
      final status = error.statusCode;
      final msg = error.message.toLowerCase();
      if (status == 402 || _matchesQuotaExhausted(msg)) {
        return AiErrorKind.quotaExhausted;
      }
      if (status == 415 || _matchesUnsupportedAudio(msg)) {
        return AiErrorKind.unsupportedAudio;
      }
      if (_matchesMaxTokens(msg)) return AiErrorKind.maxTokens;
      if (_matchesSafety(msg)) return AiErrorKind.safetyBlocked;
      if (status == 408 || _matchesTimeout(msg)) return AiErrorKind.timeout;
      if (status == 401 || status == 403 || _matchesAuth(msg)) {
        return AiErrorKind.auth;
      }
      if (status == 429 || _matchesRateLimited(msg)) {
        return AiErrorKind.rateLimited;
      }
      if (_matchesNetwork(msg)) return AiErrorKind.network;
      if (_matchesEmpty(msg)) return AiErrorKind.emptyResponse;
      return AiErrorKind.unknown;
    }

    final s = _stripExceptionPrefix(error.toString()).toLowerCase();
    if (_matchesTimeout(s)) return AiErrorKind.timeout;
    if (_matchesNetwork(s)) return AiErrorKind.network;
    if (_matchesUnsupportedAudio(s)) return AiErrorKind.unsupportedAudio;
    if (_matchesQuotaExhausted(s)) return AiErrorKind.quotaExhausted;
    if (_matchesMaxTokens(s)) return AiErrorKind.maxTokens;
    if (_matchesSafety(s)) return AiErrorKind.safetyBlocked;
    if (_matchesAuth(s)) return AiErrorKind.auth;
    if (_matchesRateLimited(s)) return AiErrorKind.rateLimited;
    if (_matchesEmpty(s)) return AiErrorKind.emptyResponse;
    return AiErrorKind.unknown;
  }

  /// Returns true for billing, daily quota, credit, or token exhaustion errors.
  static bool isQuotaOrTokenError(Object? error) {
    final kind = classify(error);
    return kind == AiErrorKind.quotaExhausted || kind == AiErrorKind.maxTokens;
  }

  /// Returns true for transient connectivity or timeout failures.
  static bool isTransientNetworkError(Object? error) {
    final kind = classify(error);
    return kind == AiErrorKind.timeout || kind == AiErrorKind.network;
  }

  /// Maps [error] to an idempotent, localized ES/EN message suitable for UI.
  static String userFriendlyErrorMessage(
    dynamic error, {
    String providerName = 'Gemini',
    String language = 'es',
  }) {
    final isEn = language.toLowerCase().startsWith('en');
    if (error == null) {
      return isEn
          ? 'An error occurred while analyzing the meal. Please try again.'
          : 'Ocurrió un error al analizar la comida. Por favor, inténtalo nuevamente.';
    }

    if (error is String || error is Exception) {
      final stripped = _stripExceptionPrefix(error.toString());
      if (stripped.isNotEmpty && _isAlreadyMappedMessage(stripped)) {
        return stripped;
      }
    }

    switch (classify(error)) {
      case AiErrorKind.quotaExhausted:
        return isEn
            ? 'You have run out of quota or available tokens on $providerName. Check your plan or key in Settings.'
            : 'Te has quedado sin cuota o tokens disponibles en $providerName. Revisa tu plan o clave en Ajustes.';
      case AiErrorKind.rateLimited:
        return isEn
            ? 'Temporary request limit reached on $providerName. Wait a few seconds and try again.'
            : 'Límite temporal de solicitudes en $providerName. Espera unos segundos e inténtalo de nuevo.';
      case AiErrorKind.maxTokens:
        return isEn
            ? 'The response from $providerName hit the token limit. Try a clearer photo or raise maxOutputTokens in Settings.'
            : 'La respuesta de $providerName alcanzó el límite de tokens. Prueba con una foto más clara o aumenta maxOutputTokens en Ajustes.';
      case AiErrorKind.safetyBlocked:
        return isEn
            ? 'The AI could not analyze this photo due to safety filters. Try another shot.'
            : 'La IA no logró identificar alimentos en la foto por filtros de seguridad. Intenta con otra toma.';
      case AiErrorKind.emptyResponse:
        return isEn
            ? 'The AI could not identify food in the photo. Try a closer shot or better lighting.'
            : 'La IA no logró identificar alimentos en la foto. Intenta con una toma más cercana o mejor iluminación.';
      case AiErrorKind.unsupportedAudio:
        return isEn
            ? '$providerName does not support audio input with the active model. Use text or keyboard dictation.'
            : '$providerName no admite entrada de audio con el modelo activo. Escribe o usa el dictado del teclado.';
      case AiErrorKind.auth:
        return isEn
            ? 'Your $providerName API key is invalid or lacks permissions. Verify it in Settings.'
            : 'Tu API Key de $providerName no es válida o no tiene permisos suficientes. Verifícala en Ajustes.';
      case AiErrorKind.timeout:
        return isEn
            ? 'Analysis timed out. Internet connection was temporarily lost. Please retry or log manually.'
            : 'El tiempo de espera de análisis se agotó. Se perdió la conexión a internet temporalmente. Por favor, reintenta o usa registro manual.';
      case AiErrorKind.network:
        return isEn
            ? 'Internet connection was lost. Please check your network and try again.'
            : 'Se perdió la conexión a internet. Por favor, verifica tu red e inténtalo de nuevo.';
      case AiErrorKind.unknown:
        return isEn
            ? 'An error occurred while analyzing the meal. Please try again.'
            : 'Ocurrió un error al analizar la comida. Por favor, inténtalo nuevamente.';
    }
  }
}
