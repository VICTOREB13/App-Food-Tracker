import 'package:material_ui/material_ui.dart';
import 'package:food_tracker/core/services/nutrition/ml_kit_service.dart';
import 'package:food_tracker/core/services/theme/app_typography.dart';
import 'package:food_tracker/l10n/app_localizations.dart';
import 'package:food_tracker/features/pantry_inventory/models/pantry_item.dart';
import 'package:food_tracker/features/food_entry/services/barcode_lookup_service.dart';
import 'package:food_tracker/core/services/theme/theme_manager.dart';

Future<PantryItem?> showBarcodeScannerDialog(
  BuildContext context, {
  MlKitService? mlKitService,
}) {
  return showDialog<PantryItem>(
    context: context,
    builder: (dialogContext) => _BarcodeScannerDialog(mlKitService: mlKitService),
  );
}

class _BarcodeScannerDialog extends StatefulWidget {
  final MlKitService? mlKitService;

  const _BarcodeScannerDialog({this.mlKitService});

  @override
  State<_BarcodeScannerDialog> createState() => _BarcodeScannerDialogState();
}

class _BarcodeScannerDialogState extends State<_BarcodeScannerDialog> {
  final TextEditingController _codeController = TextEditingController();
  bool _isLoading = false;
  String? _errorMessage;

  MlKitService get _mlKit => widget.mlKitService ?? MlKitService.instance;

  Future<void> _scanWithCamera() async {
    if (_isLoading) return;
    final code = await _mlKit.scanBarcodeFromCamera();
    if (!mounted || code == null || code.trim().isEmpty) return;
    _codeController.text = code;
    await _searchBarcode(code);
  }

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _searchBarcode(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final item = await BarcodeLookupService.instance.lookupBarcode(code);
      if (!mounted) return;
      if (item != null) {
        Navigator.of(context).pop(item);
      } else {
        final l10n = AppLocalizations.of(context);
        setState(() {
          _errorMessage = l10n.barcodeProductNotFound;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      final l10n = AppLocalizations.of(context);
      setState(() {
        _errorMessage = l10n.barcodeLookupError(e.toString());
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    return AlertDialog(
      backgroundColor: AppColors.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: AppColors.border(context)),
      ),
      title: Row(
        children: [
          const Icon(Icons.qr_code_scanner, color: AppColors.carbs, size: 22),
          const SizedBox(width: 8),
          Text(
            l10n.scanBarcodeDialogTitle,
            style: AppTypography.display(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary(context),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l10n.barcodeInstruction,
            style: AppTypography.body(fontSize: 13, color: AppColors.textSecondary(context)),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _codeController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: l10n.barcodeExampleHint,
              suffixIcon: IconButton(
                icon: const Icon(Icons.search),
                onPressed: () => _searchBarcode(_codeController.text),
              ),
            ),
            onSubmitted: _searchBarcode,
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('barcode_camera_scan_button'),
              onPressed: _isLoading ? null : _scanWithCamera,
              icon: const Icon(Icons.photo_camera_outlined, size: 18),
              label: Text(
                l10n.scanBarcodeWithCamera,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTypography.body(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          if (_isLoading) ...[
            const SizedBox(height: 16),
            const Center(child: CircularProgressIndicator()),
          ],
          if (_errorMessage != null) ...[
            const SizedBox(height: 12),
            Text(
              _errorMessage!,
              style: AppTypography.body(
                 fontSize: 12,
                 fontWeight: FontWeight.w600,
                 color: AppColors.primary,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.cancel, style: AppTypography.body(color: AppColors.textSecondary(context))),
        ),
        ElevatedButton(
          onPressed: _isLoading ? null : () => _searchBarcode(_codeController.text),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Text(l10n.searchAction, style: AppTypography.body(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}
