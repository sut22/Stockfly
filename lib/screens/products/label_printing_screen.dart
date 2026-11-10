import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../models/product.dart';
import '../../providers/products_provider.dart';

enum _PrintMode { a4, thermal }

enum _QrSource { sku, barcode }

class _SizePreset {
  final String name;
  final double w, h, gapX, gapY, margin;

  const _SizePreset(
      this.name,
      this.w,
      this.h, {
        this.gapX = 0,
        this.gapY = 0,
        this.margin = 3,
      });
}

const _custom = 'Personalizado';

const _a4Presets = <_SizePreset>[
  _SizePreset('63.5 × 33.9 mm (24 por hoja)', 63.5, 33.9, gapX: 2.5),
  _SizePreset('38 × 21 mm (65 por hoja)', 38.1, 21.2, gapX: 2.5),
  _SizePreset('99 × 38 mm (14 por hoja)', 99.1, 38.1, gapX: 2.5),
];

const _thermalPresets = <_SizePreset>[
  _SizePreset('50 × 30 mm', 50, 30, margin: 0),
  _SizePreset('40 × 25 mm', 40, 25, margin: 0),
  _SizePreset('30 × 20 mm', 30, 20, margin: 0),
  _SizePreset('60 × 40 mm', 60, 40, margin: 0),
  _SizePreset('80 × 50 mm', 80, 50, margin: 0),
];

class LabelPrintingScreen extends StatefulWidget {
  /// Producto que aparece ya seleccionado (opcional).
  final Product? initialProduct;

  const LabelPrintingScreen({super.key, this.initialProduct});

  @override
  State<LabelPrintingScreen> createState() => _LabelPrintingScreenState();
}

class _LabelPrintingScreenState extends State<LabelPrintingScreen> {
  static const double _mm = PdfPageFormat.mm;
  static const double _a4W = 210, _a4H = 297;

  // ---- Configuración -------------------------------------------------
  _PrintMode _mode = _PrintMode.a4;
  String _presetName = _a4Presets.first.name;

  double _labelW = 63.5;
  double _labelH = 33.9;
  double _gapX = 2.5;
  double _gapY = 0.1;
  double _pageMargin = 3;
  double _innerPad = 1.5;
  double _fontScale = 1.0;
  int _skipFirst = 0;
  bool _showBorder = true;

  bool _showName = true;
  bool _showSku = true;
  bool _showBarcode = true;
  bool _showBarcodeText = true;
  bool _showQr = false;
  _QrSource _qrSource = _QrSource.sku;

  int _defaultCopies = 1;
  final Map<String, int> _qty = {};
  String _search = '';

  // ---- Vista previa --------------------------------------------------
  int _version = 0;
  Timer? _debounce;
  pw.Font? _regular;
  pw.Font? _bold;

  @override
  void initState() {
    super.initState();
    final p = widget.initialProduct;
    if (p != null) _qty[p.id] = 1;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  /// Aplica el cambio y regenera la vista previa con un pequeño retraso
  /// (evita regenerar el PDF en cada tecla).
  void _update(VoidCallback change) {
    setState(change);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () {
      if (mounted) setState(() => _version++);
    });
  }

  void _applyPreset(_SizePreset p) {
    _presetName = p.name;
    _labelW = p.w;
    _labelH = p.h;
    _gapX = p.gapX;
    _gapY = p.gapY;
    _pageMargin = p.margin;
  }

  void _changeMode(_PrintMode mode) {
    _update(() {
      _mode = mode;
      _skipFirst = 0;
      if (mode == _PrintMode.a4) {
        _applyPreset(_a4Presets.first);
        _showBorder = true;
      } else {
        _applyPreset(_thermalPresets.first);
        _showBorder = false;
      }
    });
  }

  // ---- Cálculos de la hoja A4 ---------------------------------------

  int get _cols => math.max(
    1,
    ((_a4W - 2 * _pageMargin + _gapX) / (_labelW + _gapX)).floor(),
  );

  int get _rows => math.max(
    1,
    ((_a4H - 2 * _pageMargin + _gapY) / (_labelH + _gapY)).floor(),
  );

  List<Product> _expanded(List<Product> all) {
    final result = <Product>[];
    for (final p in all) {
      final n = _qty[p.id] ?? 0;
      for (var i = 0; i < n; i++) {
        result.add(p);
      }
    }
    return result;
  }

  // ---- PDF -----------------------------------------------------------

  Future<void> _ensureFonts() async {
    if (_regular != null) return;
    try {
      _regular = await PdfGoogleFonts.robotoRegular();
      _bold = await PdfGoogleFonts.robotoBold();
    } catch (_) {
      // Sin internet: Helvetica (no dibuja bien tildes ni la ñ).
      _regular = pw.Font.helvetica();
      _bold = pw.Font.helveticaBold();
    }
  }

  Future<Uint8List> _buildPdf() async {
    final products = context.read<ProductsProvider>().products;
    final items = _expanded(products);

    await _ensureFonts();

    final doc = pw.Document(
      theme: pw.ThemeData.withFont(base: _regular, bold: _bold),
    );

    final labelW = math.max(5.0, _labelW);
    final labelH = math.max(5.0, _labelH);

    if (items.isEmpty) {
      doc.addPage(
        pw.Page(
          pageFormat: _mode == _PrintMode.a4
              ? PdfPageFormat.a4
              : PdfPageFormat(labelW * _mm, labelH * _mm),
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Center(
            child: pw.Text(
              'Selecciona productos',
              style: const pw.TextStyle(fontSize: 10),
            ),
          ),
        ),
      );
      return doc.save();
    }

    if (_mode == _PrintMode.thermal) {
      // Una etiqueta por página: así la impresora corta etiqueta por etiqueta.
      final format = PdfPageFormat(labelW * _mm, labelH * _mm);

      for (final p in items) {
        doc.addPage(
          pw.Page(
            pageFormat: format,
            margin: pw.EdgeInsets.zero,
            build: (_) => _buildLabel(p),
          ),
        );
      }

      return doc.save();
    }

    // A4: cuadrícula de etiquetas centrada en la hoja.
    final cols = _cols;
    final rows = _rows;
    final perPage = cols * rows;

    final slots = <Product?>[
      ...List<Product?>.filled(math.max(0, _skipFirst), null),
      ...items,
    ];

    final gridW = cols * labelW + (cols - 1) * _gapX;
    final gridH = rows * labelH + (rows - 1) * _gapY;
    final offX = math.max(0.0, (_a4W - gridW) / 2) * _mm;
    final offY = math.max(0.0, (_a4H - gridH) / 2) * _mm;

    for (var start = 0; start < slots.length; start += perPage) {
      final chunk = slots.sublist(
        start,
        math.min(start + perPage, slots.length),
      );

      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Padding(
            padding: pw.EdgeInsets.only(left: offX, top: offY),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                for (var r = 0; r < rows; r++)
                  if (r * cols < chunk.length)
                    pw.Padding(
                      padding: pw.EdgeInsets.only(bottom: _gapY * _mm),
                      child: pw.Row(
                        children: [
                          for (var c = 0; c < cols; c++)
                            pw.Padding(
                              padding: pw.EdgeInsets.only(
                                right: c < cols - 1 ? _gapX * _mm : 0,
                              ),
                              child: (r * cols + c) < chunk.length &&
                                  chunk[r * cols + c] != null
                                  ? _buildLabel(chunk[r * cols + c]!)
                                  : pw.SizedBox(
                                width: labelW * _mm,
                                height: labelH * _mm,
                              ),
                            ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
        ),
      );
    }

    return doc.save();
  }

  pw.Widget _buildLabel(Product p) {
    final w = math.max(5.0, _labelW) * _mm;
    final h = math.max(5.0, _labelH) * _mm;
    final pad = _innerPad * _mm;

    final fs = (_labelH * 0.2).clamp(5.0, 11.0) * _fontScale;

    final barcodeValue =
    (p.barcode ?? '').trim().isNotEmpty ? p.barcode!.trim() : p.sku;
    final qrData = _qrSource == _QrSource.barcode ? barcodeValue : p.sku;

    final showQr = _showQr && qrData.isNotEmpty;
    final showBarcode = _showBarcode && barcodeValue.isNotEmpty;

    final innerH = math.max(1.0, h - 2 * pad);
    final qrSize = showQr ? math.min(innerH, w * 0.4) : 0.0;
    final textW = math.max(1.0, w - 2 * pad - (showQr ? qrSize + pad : 0));

    // Estimación de líneas del nombre (1 o 2) para repartir la altura.
    final charsPerLine = math.max(1.0, textW / (fs * 0.5));
    final nameLines = _showName
        ? (p.name.length / charsPerLine).ceil().clamp(1, 2)
        : 0;
    final nameH = nameLines * fs * 1.25;
    final skuH = _showSku ? fs * 1.25 : 0.0;
    const gap = 0.6 * _mm;

    final used = nameH + skuH + gap * 2;
    final barH = math.max(6 * _mm, innerH - used);

    final left = <pw.Widget>[
      if (_showName)
        pw.Text(
          p.name,
          maxLines: 2,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(
            fontSize: fs,
            fontWeight: pw.FontWeight.bold,
          ),
        ),
      if (showBarcode) ...[
        pw.SizedBox(height: gap),
        _barcodeWidget(barcodeValue, textW, barH, fs * 0.9),
      ],
      if (_showSku) ...[
        pw.SizedBox(height: gap),
        pw.Text(
          'SKU: ${p.sku}',
          maxLines: 1,
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: fs * 0.9),
        ),
      ],
    ];

    return pw.ClipRect(
      child: pw.Container(
        width: w,
        height: h,
        padding: pw.EdgeInsets.all(pad),
        decoration: _showBorder
            ? pw.BoxDecoration(
          border: pw.Border.all(width: 0.3, color: PdfColors.grey600),
        )
            : null,
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            pw.Expanded(
              child: pw.Column(
                mainAxisAlignment: pw.MainAxisAlignment.center,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: left,
              ),
            ),
            if (showQr) ...[
              pw.SizedBox(width: pad),
              pw.BarcodeWidget(
                barcode: pw.Barcode.qrCode(),
                data: qrData,
                width: qrSize,
                height: qrSize,
                drawText: false,
              ),
            ],
          ],
        ),
      ),
    );
  }

  pw.Widget _barcodeWidget(String data, double w, double h, double fontSize) {
    final ean13 = pw.Barcode.ean13();

    // EAN-13 si tiene 13 dígitos con dígito verificador correcto;
    // en cualquier otro caso, Code 128 (acepta SKU con letras y guiones).
    final barcode = RegExp(r'^\d{13}$').hasMatch(data) && ean13.isValid(data)
        ? ean13
        : pw.Barcode.code128();

    if (!barcode.isValid(data)) {
      return pw.Text(
        'Código no válido',
        style: pw.TextStyle(fontSize: fontSize),
      );
    }

    return pw.BarcodeWidget(
      barcode: barcode,
      data: data,
      width: w,
      height: h,
      drawText: _showBarcodeText,
      textStyle: pw.TextStyle(fontSize: fontSize),
    );
  }

  // ---- UI ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 900;

        if (wide) {
          return Scaffold(
            backgroundColor: Colors.grey.shade100,
            appBar: _appBar(),
            body: Row(
              children: [
                SizedBox(width: 440, child: _settingsPanel()),
                const VerticalDivider(width: 1),
                Expanded(child: _previewPanel()),
              ],
            ),
          );
        }

        // Pantallas angostas (teléfono): dos pestañas.
        return DefaultTabController(
          length: 2,
          child: Scaffold(
            backgroundColor: Colors.grey.shade100,
            appBar: _appBar(
              bottom: const TabBar(
                indicatorColor: Colors.white,
                labelColor: Colors.white,
                unselectedLabelColor: Colors.white70,
                tabs: [
                  Tab(text: 'Configuración'),
                  Tab(text: 'Vista previa'),
                ],
              ),
            ),
            body: TabBarView(
              children: [_settingsPanel(), _previewPanel()],
            ),
          ),
        );
      },
    );
  }

  AppBar _appBar({PreferredSizeWidget? bottom}) {
    return AppBar(
      title: const Text(
        'Imprimir etiquetas',
        style: TextStyle(fontWeight: FontWeight.bold),
      ),
      backgroundColor: AppTheme.navy,
      foregroundColor: Colors.white,
      bottom: bottom,
    );
  }

  Widget _previewPanel() {
    final format = _mode == _PrintMode.a4
        ? PdfPageFormat.a4
        : PdfPageFormat(
      math.max(5.0, _labelW) * _mm,
      math.max(5.0, _labelH) * _mm,
    );

    return PdfPreview(
      key: ValueKey(_version),
      build: (_) => _buildPdf(),
      initialPageFormat: format,
      canChangePageFormat: false,
      canChangeOrientation: false,
      canDebug: false,
      pdfFileName: 'etiquetas.pdf',
      maxPageWidth: 700,
      previewPageMargin: const EdgeInsets.all(12),
    );
  }

  Widget _settingsPanel() {
    final products = context.watch<ProductsProvider>().products;
    final total = _expanded(products).length;

    final summary = _mode == _PrintMode.a4
        ? () {
      final perPage = _cols * _rows;
      final sheets = total + _skipFirst == 0
          ? 0
          : ((total + _skipFirst) / perPage).ceil();
      return '$total etiquetas · $sheets hoja(s) · '
          '${_cols}×$_rows por hoja';
    }()
        : '$total etiquetas · 1 por página';

    final presets = _mode == _PrintMode.a4 ? _a4Presets : _thermalPresets;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // MODO
        SegmentedButton<_PrintMode>(
          segments: const [
            ButtonSegment(
              value: _PrintMode.a4,
              icon: Icon(Icons.description_outlined),
              label: Text('Hoja A4'),
            ),
            ButtonSegment(
              value: _PrintMode.thermal,
              icon: Icon(Icons.receipt_outlined),
              label: Text('Térmica'),
            ),
          ],
          selected: {_mode},
          onSelectionChanged: (s) => _changeMode(s.first),
        ),
        const SizedBox(height: 8),
        Text(
          summary,
          style: TextStyle(
            color: AppTheme.navy,
            fontWeight: FontWeight.w600,
          ),
        ),

        // CONTENIDO
        _section('Contenido de la etiqueta', [
          _switch('Nombre del producto', _showName,
                  (v) => _update(() => _showName = v)),
          _switch('Código de barras', _showBarcode,
                  (v) => _update(() => _showBarcode = v)),
          if (_showBarcode)
            _switch('Número bajo el código de barras', _showBarcodeText,
                    (v) => _update(() => _showBarcodeText = v)),
          _switch('SKU', _showSku, (v) => _update(() => _showSku = v)),
          _switch('Código QR', _showQr, (v) => _update(() => _showQr = v)),
          if (_showQr) ...[
            const SizedBox(height: 4),
            SegmentedButton<_QrSource>(
              segments: const [
                ButtonSegment(value: _QrSource.sku, label: Text('QR = SKU')),
                ButtonSegment(
                  value: _QrSource.barcode,
                  label: Text('QR = Código'),
                ),
              ],
              selected: {_qrSource},
              onSelectionChanged: (s) =>
                  _update(() => _qrSource = s.first),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'Si el producto no tiene código de barras, se usa el SKU.',
            style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
          ),
        ]),

        // TAMAÑO
        _section('Tamaño de la etiqueta', [
          DropdownButtonFormField<String>(
            key: ValueKey('preset-$_mode-$_presetName'),
            initialValue: _presetName,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Formato'),
            items: [
              for (final p in presets)
                DropdownMenuItem(value: p.name, child: Text(p.name)),
              const DropdownMenuItem(value: _custom, child: Text(_custom)),
            ],
            onChanged: (value) {
              if (value == null) return;
              _update(() {
                if (value == _custom) {
                  _presetName = _custom;
                } else {
                  _applyPreset(presets.firstWhere((p) => p.name == value));
                }
              });
            },
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _NumField(
                  label: 'Ancho',
                  suffix: 'mm',
                  value: _labelW,
                  onChanged: (v) => _update(() {
                    _labelW = v;
                    _presetName = _custom;
                  }),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _NumField(
                  label: 'Alto',
                  suffix: 'mm',
                  value: _labelH,
                  onChanged: (v) => _update(() {
                    _labelH = v;
                    _presetName = _custom;
                  }),
                ),
              ),
            ],
          ),
          if (_mode == _PrintMode.a4) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _NumField(
                    label: 'Espacio horizontal',
                    suffix: 'mm',
                    value: _gapX,
                    onChanged: (v) => _update(() {
                      _gapX = v;
                      _presetName = _custom;
                    }),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _NumField(
                    label: 'Espacio vertical',
                    suffix: 'mm',
                    value: _gapY,
                    onChanged: (v) => _update(() {
                      _gapY = v;
                      _presetName = _custom;
                    }),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _NumField(
                    label: 'Margen de hoja',
                    suffix: 'mm',
                    value: _pageMargin,
                    onChanged: (v) => _update(() => _pageMargin = v),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _NumField(
                    label: 'Saltar primeras',
                    suffix: 'etiq.',
                    value: _skipFirst.toDouble(),
                    onChanged: (v) => _update(() => _skipFirst = v.toInt()),
                  ),
                ),
              ],
            ),
            _switch('Mostrar borde (guía de corte)', _showBorder,
                    (v) => _update(() => _showBorder = v)),
          ],
          const SizedBox(height: 12),
          _NumField(
            label: 'Margen interno',
            suffix: 'mm',
            value: _innerPad,
            onChanged: (v) => _update(() => _innerPad = v),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Text('Tamaño de texto'),
              Expanded(
                child: Slider(
                  value: _fontScale,
                  min: 0.6,
                  max: 1.6,
                  divisions: 10,
                  label: '${(_fontScale * 100).round()}%',
                  onChanged: (v) => _update(() => _fontScale = v),
                ),
              ),
            ],
          ),
        ]),

        // PRODUCTOS
        _section('Productos a imprimir', [
          _NumField(
            label: 'Copias al seleccionar',
            suffix: '',
            value: _defaultCopies.toDouble(),
            onChanged: (v) =>
                setState(() => _defaultCopies = math.max(1, v.toInt())),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: const InputDecoration(
              hintText: 'Buscar por nombre, SKU o código',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 4),
          _productList(products),
        ]),
      ],
    );
  }

  Widget _productList(List<Product> products) {
    final q = _search.trim().toLowerCase();

    final filtered = products.where((p) {
      return q.isEmpty ||
          p.name.toLowerCase().contains(q) ||
          p.sku.toLowerCase().contains(q) ||
          (p.barcode ?? '').toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            TextButton(
              onPressed: () => _update(() {
                for (final p in filtered) {
                  _qty[p.id] = _defaultCopies;
                }
              }),
              child: const Text('Seleccionar todos'),
            ),
            TextButton(
              onPressed: () => _update(() => _qty.clear()),
              child: const Text('Ninguno'),
            ),
          ],
        ),
        SizedBox(
          height: 340,
          child: filtered.isEmpty
              ? const Center(child: Text('No hay productos.'))
              : ListView.builder(
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final p = filtered[index];
              final qty = _qty[p.id] ?? 0;

              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: Checkbox(
                  value: qty > 0,
                  onChanged: (v) => _update(() {
                    if (v == true) {
                      _qty[p.id] = _defaultCopies;
                    } else {
                      _qty.remove(p.id);
                    }
                  }),
                ),
                title: Text(
                  p.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text('SKU: ${p.sku}'),
                trailing: qty > 0
                    ? Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () => _update(() {
                        if (qty <= 1) {
                          _qty.remove(p.id);
                        } else {
                          _qty[p.id] = qty - 1;
                        }
                      }),
                    ),
                    _QtyField(
                      key: ValueKey('qty-${p.id}'),
                      value: qty,
                      onChanged: (v) => _update(() {
                        if (v <= 0) {
                          _qty.remove(p.id);
                        } else {
                          _qty[p.id] = v;
                        }
                      }),
                    ),
                    IconButton(
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () =>
                          _update(() => _qty[p.id] = qty + 1),
                    ),
                  ],
                )
                    : null,
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _section(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Card(
        color: Colors.white,
        elevation: 1,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navy,
                ),
              ),
              const SizedBox(height: 8),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _switch(String label, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(label),
      value: value,
      onChanged: onChanged,
    );
  }
}

/// Campo numérico que se mantiene sincronizado cuando cambia el preset.
class _NumField extends StatefulWidget {
  final String label;
  final String suffix;
  final double value;
  final ValueChanged<double> onChanged;

  const _NumField({
    required this.label,
    required this.suffix,
    required this.value,
    required this.onChanged,
  });

  @override
  State<_NumField> createState() => _NumFieldState();
}

class _NumFieldState extends State<_NumField> {
  late final TextEditingController _controller =
  TextEditingController(text: _fmt(widget.value));
  final FocusNode _focus = FocusNode();

  static String _fmt(double v) =>
      v == v.roundToDouble() ? v.toInt().toString() : v.toString();

  double? _parse(String text) => double.tryParse(text.replaceAll(',', '.'));

  @override
  void didUpdateWidget(covariant _NumField oldWidget) {
    super.didUpdateWidget(oldWidget);

    final parsed = _parse(_controller.text);

    final differs = parsed != null
        ? parsed != widget.value
        : !_focus.hasFocus;

    if (differs) _controller.text = _fmt(widget.value);
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      focusNode: _focus,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: widget.label,
        suffixText: widget.suffix.isEmpty ? null : widget.suffix,
      ),
      onChanged: (text) {
        final v = _parse(text);
        if (v != null && v >= 0) widget.onChanged(v);
      },
    );
  }
}

/// Campo pequeño para escribir la cantidad de copias de un producto.
/// Si se deja vacío o en 0 al salir del campo, el producto se deselecciona.
class _QtyField extends StatefulWidget {
  final int value;
  final ValueChanged<int> onChanged;

  const _QtyField({super.key, required this.value, required this.onChanged});

  @override
  State<_QtyField> createState() => _QtyFieldState();
}

class _QtyFieldState extends State<_QtyField> {
  late final TextEditingController _controller =
  TextEditingController(text: '${widget.value}');
  final FocusNode _focus = FocusNode();

  @override
  void initState() {
    super.initState();

    _focus.addListener(() {
      if (_focus.hasFocus) {
        _controller.selection = TextSelection(
          baseOffset: 0,
          extentOffset: _controller.text.length,
        );
        return;
      }

      // Al salir del campo: vacío o 0 = quitar el producto.
      final v = int.tryParse(_controller.text.trim()) ?? 0;
      if (v <= 0) widget.onChanged(0);
    });
  }

  @override
  void didUpdateWidget(covariant _QtyField oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Sincroniza cuando cambia con los botones + / −.
    final typed = int.tryParse(_controller.text.trim());
    if (typed != widget.value && !_focus.hasFocus) {
      _controller.text = '${widget.value}';
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 52,
      child: TextField(
        controller: _controller,
        focusNode: _focus,
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        style: const TextStyle(fontWeight: FontWeight.bold),
        decoration: const InputDecoration(
          isDense: true,
          contentPadding: EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        ),
        onChanged: (text) {
          final v = int.tryParse(text);
          if (v != null && v >= 1) widget.onChanged(v);
        },
        onSubmitted: (text) {
          final v = int.tryParse(text) ?? 0;
          widget.onChanged(v);
        },
      ),
    );
  }
}