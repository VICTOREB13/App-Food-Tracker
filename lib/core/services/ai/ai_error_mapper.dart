import 'dart:async';
import 'dart:io';

/// Maps low-level AI/network exceptions to concise user-facing Spanish messages.
class AiErrorMapper {
  static String userFriendlyErrorMessage(dynamic error, {String providerName = 'Gemini'}) {
    if (error == null) {
      return 'Ocurrió un error al analizar la comida. Por favor, inténtalo nuevamente.';
    }
    final s = error.toString().toLowerCase();
    if (error is String &&
        (s.startsWith('se perdió') ||
            s.startsWith('tu api key') ||
            s.startsWith('has alcanzado') ||
            s.startsWith('la ia no') ||
            s.startsWith('ocurrió') ||
            s.startsWith('el tiempo'))) {
      return error;
    }
    if (error is TimeoutException || s.contains('timeout')) {
      return 'El tiempo de espera de análisis se agotó. Se perdió la conexión a internet temporalmente. Por favor, reintenta o usa registro manual.';
    }
    if (error is SocketException ||
        s.contains('socket') ||
        s.contains('clientexception') ||
        s.contains('unreachable') ||
        s.contains('lookup')) {
      return 'Se perdió la conexión a internet. Por favor, verifica tu red e inténtalo de nuevo.';
    }
    if (s.contains('api key') ||
        s.contains('permission_denied') ||
        s.contains('401') ||
        s.contains('403')) {
      return 'Tu API Key de $providerName no es válida o no tiene permisos suficientes. Verifícala en Ajustes.';
    }
    if (s.contains('429') ||
        s.contains('resource_exhausted') ||
        s.contains('quota') ||
        s.contains('rate limit')) {
      return 'Has alcanzado el límite de solicitudes de $providerName. Por favor, espera unos segundos e inténtalo de nuevo.';
    }
    if (s.contains('safety') ||
        s.contains('blocked') ||
        s.contains('vacía') ||
        s.contains('empty') ||
        s.contains('no logr')) {
      return 'La IA no logró identificar alimentos en la foto. Intenta con una toma más cercana o mejor iluminación.';
    }
    return 'Ocurrió un error al analizar la comida. Por favor, inténtalo nuevamente.';
  }
}
