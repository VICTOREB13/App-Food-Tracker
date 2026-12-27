import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:food_tracker/core/services/nutrition/open_food_facts_service.dart';

class _CapturingHttpClient extends http.BaseClient {
  final Future<http.StreamedResponse> Function(http.BaseRequest request) handler;
  _CapturingHttpClient(this.handler);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) => handler(request);
}

void main() {
  group('OpenFoodFactsService payload field filtering', () {
    test('fetchProductByBarcode requests compact fields query parameter', () async {
      Uri? capturedUri;
      final client = _CapturingHttpClient((request) async {
        capturedUri = request.url;
        final body = json.encode({
          'status': 1,
          'product': {
            'product_name_es': 'Avena Integral',
            'brands': 'Quaker',
            'categories': 'Cereales, Desayuno',
            'nutriments': {
              'energy-kcal_100g': 375,
              'proteins_100g': 13,
              'carbohydrates_100g': 67,
              'fat_100g': 7,
            },
          },
        });
        return http.StreamedResponse(
          Stream.value(utf8.encode(body)),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = OpenFoodFactsService.withClient(client);
      final item = await service.fetchProductByBarcode('030000010402');

      expect(capturedUri, isNotNull);
      expect(
        capturedUri!.queryParameters['fields'],
        equals(
          'product_name_es,product_name,generic_name_es,generic_name,'
          'brands,categories,nutriments',
        ),
      );
      expect(item?.name, equals('Avena Integral'));
      expect(item?.brand, equals('Quaker'));
      expect(item?.category, equals('Cereales'));
      expect(item?.calories, equals(375.0));
    });

    test('searchProductsByText includes code and nutrition fields query parameter', () async {
      Uri? capturedUri;
      final client = _CapturingHttpClient((request) async {
        capturedUri = request.url;
        final body = json.encode({
          'products': [
            {
              'code': '7501055300075',
              'product_name': 'Agua Mineral',
              'brands': 'Topo Chico',
              'categories': 'Bebidas',
              'nutriments': {
                'energy-kcal_100g': 0,
                'proteins_100g': 0,
                'carbohydrates_100g': 0,
                'fat_100g': 0,
                'sodium_100g': 0.01,
              },
            },
          ],
        });
        return http.StreamedResponse(
          Stream.value(utf8.encode(body)),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final service = OpenFoodFactsService.withClient(client);
      final items = await service.searchProductsByText('agua mineral', pageSize: 5);

      expect(capturedUri, isNotNull);
      expect(capturedUri!.queryParameters['page_size'], equals('5'));
      expect(
        capturedUri!.queryParameters['fields'],
        equals(
          'code,product_name_es,product_name,generic_name_es,generic_name,'
          'brands,categories,nutriments',
        ),
      );
      expect(items, hasLength(1));
      expect(items.single.barcode, equals('7501055300075'));
      expect(items.single.sodium, closeTo(10.0, 0.01));
    });
  });
}
