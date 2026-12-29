import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:food_tracker/core/domain/pantry_item.dart';
import 'package:food_tracker/core/services/ai/ai_persistent_cache.dart';
import 'package:food_tracker/core/services/ai/gemini_resilience_helper.dart';
import 'package:food_tracker/core/services/ai/gemini_rest_client.dart';
import 'package:food_tracker/core/services/ai/sha256_util.dart';
import 'package:food_tracker/core/services/ai/vision_payload_preparer.dart';
import 'package:food_tracker/core/services/nutrition/ml_kit_service.dart';
import 'package:food_tracker/core/services/nutrition/nutrition_label_text_parser.dart';
import 'package:food_tracker/core/services/media/image_processing_service.dart';
import 'package:food_tracker/core/services/storage/secure_storage_service.dart';

/// Service specialized in OCR parsing of commercial Nutrition Facts labels.
/// Stage 1 uses bundled on-device ML Kit OCR + local regex/Atwater validation.
/// Stage 2 falls back to text-only Gemini parsing (zero image tokens).
/// Stage 3 falls back to Gemini Vision only when ML Kit yields no usable text.
class NutritionLabelScannerService {
  final String? _apiKey;
  final SecureStorageService _secureStorage;
  final GeminiRestClient _restClient;
  final MlKitService _mlKitService;
  final AiPersistentCache _persistentCache;
  final ImageProcessingService _imageProcessor;
  final VisionPayloadPreparer _payloadPreparer;

  static NutritionLabelScannerService? _mockInstance;
  static final NutritionLabelScannerService _defaultInstance = NutritionLabelScannerService();

  static NutritionLabelScannerService get instance => _mockInstance ?? _defaultInstance;

  @visibleForTesting
  static void setMockInstance(NutritionLabelScannerService? mock) => _mockInstance = mock;

  NutritionLabelScannerService({
    String? apiKey,
    SecureStorageService? secureStorageService,
    GeminiRestClient? restClient,
    MlKitService? mlKitService,
    AiPersistentCache? persistentCache,
    ImageProcessingService? imageProcessor,
    VisionPayloadPreparer? payloadPreparer,
  })  : _apiKey = apiKey,
        _secureStorage = secureStorageService ?? SecureStorageService.instance,
        _restClient = restClient ?? GeminiRestClient.instance,
        _mlKitService = mlKitService ?? MlKitService.instance,
        _persistentCache = persistentCache ?? AiPersistentCache.instance,
        _imageProcessor = imageProcessor ?? ImageProcessingService.instance,
        _payloadPreparer = payloadPreparer ?? VisionPayloadPreparer(imageProcessor: imageProcessor);

  static const String defaultModel = 'gemini-3.8-flash';
  static const String fallbackModel = 'gemini-3.6-flash';

  static const Map<String, dynamic> _labelSchema = {
    'type': 'object',
    'description': 'Extracción estructurada de etiqueta de información nutricional comercial',
    'required': ['nombre_producto', 'calorias', 'proteinas', 'carbohidratos', 'grasas'],
    'properties': {
      'nombre_producto': {'type': 'string', 'description': 'Nombre comercial del alimento'},
      'marca': {'type': 'string', 'description': 'Marca fabricante o comercial'},
      'categoria': {'type': 'string', 'description': 'Categoría (ej. Granos, Lácteos, Carnes, Snacks, Bebidas)'},
      'tamano_porcion': {'type': 'number', 'description': 'Tamaño numérico de la porción (ej. 100 o 30)'},
      'unidad_porcion': {'type': 'string', 'description': 'Unidad de la porción (g, ml, oz, porcion)'},
      'calorias': {'type': 'number', 'description': 'Calorías por porción en kcal'},
      'proteinas': {'type': 'number', 'description': 'Proteínas por porción en gramos'},
      'carbohidratos': {'type': 'number', 'description': 'Carbohidratos por porción en gramos'},
      'grasas': {'type': 'number', 'description': 'Grasas totales por porción en gramos'},
      'fibra': {'type': 'number', 'description': 'Fibra dietaria por porción en gramos'},
      'sodio_mg': {'type': 'number', 'description': 'Sodio por porción en miligramos (mg)'},
      'azucar': {'type': 'number', 'description': 'Azúcares totales por porción en gramos'},
      'palabras_clave': {'type': 'string', 'description': 'Palabras clave de comidas derivadas, separadas por coma'},
    },
  };

  Future<PantryItem?> _readCachedItem(String key) async {
    final json = await _persistentCache.getJson(key);
    if (json is! Map<String, dynamic>) return null;
    try { return PantryItem.fromJson(json); } catch (_) { return null; }
  }

  Future<PantryItem?> scanNutritionLabel({
    Uint8List? imageBytes,
    String? imagePath,
    String? brandHint,
  }) async {
    final cleanPath = imagePath?.trim() ?? '';
    final hasPath = cleanPath.isNotEmpty;
    final hasBytes = imageBytes != null && imageBytes.isNotEmpty;
    if (!hasPath && !hasBytes) {
      throw ArgumentError('Either imagePath or non-empty imageBytes must be provided.');
    }

    String? imgCacheKey;
    if (hasBytes) {
      imgCacheKey = AiPersistentCache.buildHashKey('nutrition_label', [
        defaultModel, 'img', sha256Hex(imageBytes), (brandHint ?? '').trim().toLowerCase(),
      ]);
      final imgHit = await _readCachedItem(imgCacheKey);
      if (imgHit != null) return imgHit;
    }

    // Stage 1: On-device bundled ML Kit OCR (path-first avoids full raw JPEG in Dart RAM).
    final ocrResult = hasPath
        ? await _mlKitService.ocrFromPath(cleanPath)
        : await _mlKitService.ocrFromBytes(imageBytes!);
    final ocrText = ocrResult?.text.trim() ?? '';
    if (ocrText.isNotEmpty) {
      final localParsed = NutritionLabelTextParser.parse(ocrText, brandHint: brandHint);
      if (localParsed.isConfident) return localParsed.item;
    }

    final apiKey = _apiKey ?? await _secureStorage.getGeminiApiKey();
    if (apiKey == null || apiKey.trim().isEmpty) {
      throw Exception('Configura tu API Key de Gemini en Ajustes para escanear etiquetas.');
    }

    final brandNote = (brandHint != null && brandHint.trim().isNotEmpty)
        ? '\nPista de marca proporcionada por el usuario: "${brandHint.trim()}". Úsala para identificar el producto con precisión.'
        : '';

    // Stage 2: Text-only LLM fallback (zero image tokens) when OCR text exists.
    if (ocrText.isNotEmpty) {
      final ocrCacheKey = AiPersistentCache.buildHashKey('nutrition_label', [
        defaultModel, 'ocr', ocrText.toLowerCase(), (brandHint ?? '').trim().toLowerCase(),
      ]);
      final ocrHit = await _readCachedItem(ocrCacheKey);
      if (ocrHit != null) return ocrHit;
      final textParsed = await _parseOcrTextWithGemini(
        apiKey: apiKey, ocrText: ocrText, brandNote: brandNote, brandHint: brandHint,
      );
      if (textParsed != null) {
        await _persistentCache.putJson(
          cacheKey: ocrCacheKey, namespace: 'nutrition_label', value: textParsed.toJson(),
          modelId: defaultModel, ttl: AiPersistentCache.nutritionLabelTtl,
        );
        if (imgCacheKey != null) {
          await _persistentCache.putJson(
            cacheKey: imgCacheKey, namespace: 'nutrition_label', value: textParsed.toJson(),
            modelId: defaultModel, ttl: AiPersistentCache.nutritionLabelTtl,
          );
        }
        return textParsed;
      }
    }

    // Stage 3: Full vision fallback when ML Kit is unavailable or text parsing failed.
    final compressedBytes = await _prepareStage3Bytes(cleanPath: cleanPath, imageBytes: imageBytes);
    imgCacheKey ??= AiPersistentCache.buildHashKey('nutrition_label', [
      defaultModel, 'img', sha256Hex(compressedBytes), (brandHint ?? '').trim().toLowerCase(),
    ]);
    final preparedHit = await _readCachedItem(imgCacheKey);
    if (preparedHit != null) return preparedHit;
    final promptText =
        'Eres un experto en lectura clínica y análisis OCR de etiquetas nutricionales comerciales.\n'
        'Analiza la tabla nutricional y empaque de la foto. Extrae valores por porción declarada '
        'e infiere palabras clave habituales para asociar en la despensa.$brandNote';
    final contents = [
      {'parts': [{'text': promptText}, {'inlineData': {'mimeType': 'image/jpeg', 'data': base64Encode(compressedBytes)}}]},
    ];
    final result = await _invokeGeminiLabelExtraction(
      apiKey: apiKey, contents: contents, brandHint: brandHint,
      mediaResolution: 'MEDIA_RESOLUTION_HIGH', operation: 'nutrition_label_scan',
    );
    if (result != null) {
      await _persistentCache.putJson(
        cacheKey: imgCacheKey, namespace: 'nutrition_label', value: result.toJson(),
        modelId: defaultModel, ttl: AiPersistentCache.nutritionLabelTtl,
      );
    }
    return result;
  }

  Future<Uint8List> _prepareStage3Bytes({
    required String cleanPath,
    required Uint8List? imageBytes,
  }) async {
    if (cleanPath.isNotEmpty) {
      final native = await _imageProcessor.compressAndResizeFileAsync(
        cleanPath,
        targetMaxDimension: ImageProcessingService.maxDimension,
        quality: ImageProcessingService.jpegQuality,
      );
      final scaled = native?.primaryBytes;
      if (scaled != null && scaled.isNotEmpty) return scaled;
      final diskBytes = await File(cleanPath).readAsBytes();
      return _payloadPreparer.prepareBytes(diskBytes, maxDimension: ImageProcessingService.maxDimension);
    }
    return _payloadPreparer.prepareBytes(imageBytes!, maxDimension: ImageProcessingService.maxDimension);
  }

  Future<PantryItem?> _parseOcrTextWithGemini({
    required String apiKey,
    required String ocrText,
    required String brandNote,
    String? brandHint,
  }) async {
    final contents = [{'parts': [{'text': 'Extrae la información nutricional por porción desde este texto OCR de etiqueta comercial.$brandNote\n\nTEXTO OCR:\n$ocrText'}]}];
    return _invokeGeminiLabelExtraction(apiKey: apiKey, contents: contents, brandHint: brandHint, operation: 'nutrition_label_ocr_text_fallback')
        .catchError((Object e) { debugPrint('NutritionLabelScannerService: text-only fallback failed: $e'); return null; });
  }

  Future<PantryItem?> _invokeGeminiLabelExtraction({
    required String apiKey,
    required List<Map<String, dynamic>> contents,
    String? brandHint,
    String? mediaResolution,
    required String operation,
  }) {
    final systemInstruction = {'parts': [{'text': 'Eres un sistema OCR especializado en parsing estructurado de etiquetas de alimentos comerciales.'}]};
    return GeminiResilienceHelper.executeWithRetry<PantryItem?>(
      primaryModel: defaultModel, secondaryModel: fallbackModel,
      action: (attempt, currentModel) async {
        final generationConfig = GeminiRestClient.buildGenerationConfig(
          model: currentModel, thinkingLevel: 'LOW', temperature: 1.0,
          responseMimeType: 'application/json', responseSchema: _labelSchema, mediaResolution: mediaResolution,
        );
        final text = await _restClient.generateContent(
          apiKey: apiKey, model: currentModel, contents: contents, systemInstruction: systemInstruction,
          generationConfig: generationConfig, timeout: const Duration(seconds: 30), operation: operation,
        );
        return text.trim().isEmpty ? null : parsePantryItemJson(text, brandHint: brandHint);
      },
    );
  }

  static PantryItem? parsePantryItemJson(String jsonText, {String? brandHint}) {
    try {
      var clean = jsonText.trim();
      if (clean.startsWith('```json')) clean = clean.substring(7);
      if (clean.startsWith('```')) clean = clean.substring(3);
      if (clean.endsWith('```')) clean = clean.substring(0, clean.length - 3);
      final dynamic decoded = json.decode(clean.trim());
      if (decoded is! Map<String, dynamic>) return null;
      final name = decoded['nombre_producto']?.toString().trim();
      if (name == null || name.isEmpty) return null;
      return PantryItem(
        name: name, brand: decoded['marca']?.toString().trim() ?? brandHint,
        category: decoded['categoria']?.toString().trim() ?? 'Despensa',
        calories: (decoded['calorias'] as num?)?.toDouble() ?? 0.0,
        protein: (decoded['proteinas'] as num?)?.toDouble() ?? 0.0,
        carbs: (decoded['carbohidratos'] as num?)?.toDouble() ?? 0.0,
        fat: (decoded['grasas'] as num?)?.toDouble() ?? 0.0,
        servingSize: (decoded['tamano_porcion'] as num?)?.toDouble() ?? 100.0,
        servingUnit: decoded['unidad_porcion']?.toString().trim() ?? 'g',
        fiber: (decoded['fibra'] as num?)?.toDouble() ?? 0.0,
        sodium: (decoded['sodio_mg'] as num?)?.toDouble() ?? 0.0,
        sugar: (decoded['azucar'] as num?)?.toDouble() ?? 0.0,
        matchKeywords: decoded['palabras_clave']?.toString().trim(),
        isVerifiedByUser: true,
      );
    } catch (e) {
      debugPrint('NutritionLabelScannerService: error parsing label JSON: $e');
      return null;
    }
  }
}
