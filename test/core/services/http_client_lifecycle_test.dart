import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:food_tracker/core/services/ai/gemini_model_service.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/openai_compatible_rest_client.dart';
import 'package:food_tracker/core/services/nutrition/open_food_facts_service.dart';
import 'package:food_tracker/core/services/nutrition/usda_food_data_service.dart';

class _TrackingHttpClient extends http.BaseClient {
  int closeCalls = 0;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    throw UnimplementedError();
  }

  @override
  void close() {
    closeCalls++;
    super.close();
  }
}

void main() {
  group('HTTP client ownership & close() lifecycle', () {
    test('does not close externally injected clients on close()', () {
      final geminiRestClient = _TrackingHttpClient();
      final openAiClient = _TrackingHttpClient();
      final modelClient = _TrackingHttpClient();
      final usdaClient = _TrackingHttpClient();
      final offClient = _TrackingHttpClient();

      GeminiRestClient(client: geminiRestClient).close();
      OpenAiCompatibleRestClient(client: openAiClient).close();
      GeminiModelService(client: modelClient).close();
      UsdaFoodDataService(client: usdaClient).close();
      OpenFoodFactsService.withClient(offClient).close();

      expect(geminiRestClient.closeCalls, equals(0));
      expect(openAiClient.closeCalls, equals(0));
      expect(modelClient.closeCalls, equals(0));
      expect(usdaClient.closeCalls, equals(0));
      expect(offClient.closeCalls, equals(0));
    });

    test('closes internally owned default clients cleanly without error', () {
      expect(() => GeminiRestClient().close(), returnsNormally);
      expect(() => OpenAiCompatibleRestClient().close(), returnsNormally);
      expect(() => GeminiModelService().close(), returnsNormally);
      expect(() => UsdaFoodDataService().close(), returnsNormally);
    });
  });
}
