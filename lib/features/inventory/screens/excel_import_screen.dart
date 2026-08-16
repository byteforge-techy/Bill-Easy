import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/database/db_helper.dart';
import 'package:excel/excel.dart' hide Border;
class ExcelImportScreen extends StatefulWidget {
  const ExcelImportScreen({super.key});

  @override
  State<ExcelImportScreen> createState() => _ExcelImportScreenState();
}

class _ExcelImportScreenState extends State<ExcelImportScreen> {
  bool _importing = false;
  bool _done = false;
  int _successCount = 0;
  int _skipCount = 0;
  List<String> _errors = [];
  List<Map<String, dynamic>> _preview = [];
  bool _previewing = false;
  File? _selectedFile;

  // ── Download sample template ──────────────────────────────────────────────
  Future<void> _downloadTemplate() async {
    final excel = Excel.createExcel();
    final sheet = excel['Products'];
    // Excel.createExcel() auto-adds an empty "Sheet1" — remove it so the user
    // opens straight into the Products sheet (with headers), not a blank one.
    excel.setDefaultSheet('Products');
    if (excel.sheets.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    // Header row — styled
    final headers = [
      'Product Name', 'Selling Price', 'Purchase Price',
      'MRP', 'GST Rate (%)', 'Stock', 'Unit',
      'Category', 'HSN Code', 'Low Stock Alert', 'Barcode'
    ];

    for (var i = 0; i < headers.length; i++) {
      final cell = sheet.cell(
          CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = CellStyle(bold: true);
    }

    // Sample rows
    final samples = [
      ['Amul Milk 500ml', '28', '24', '30', '5', '50', 'piece', 'Dairy', '0401', '10', '8901020100015'],
      ['Parle-G 250g', '10', '8', '12', '12', '100', 'piece', 'Snacks', '1905', '20', '8901063010012'],
      ['Surf Excel 1kg', '185', '160', '200', '18', '30', 'piece', 'Household', '3402', '5', '8901030500018'],
      ['Fortune Rice 5kg', '320', '280', '350', '5', '20', 'kg', 'Grocery', '1006', '5', ''],
      ['Colgate 200g', '95', '80', '110', '18', '40', 'piece', 'Personal Care', '3306', '8', '8901314010019'],
    ];

    for (var r = 0; r < samples.length; r++) {
      for (var c = 0; c < samples[r].length; c++) {
        sheet.cell(
            CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1))
            .value = TextCellValue(samples[r][c]);
      }
    }

    // Set column widths
    sheet.setColumnWidth(0, 25);
    for (var i = 1; i < headers.length; i++) {
      sheet.setColumnWidth(i, 15);
    }

    // Save to temp and share
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/BillEasy_Products_Template.xlsx');
    final bytes = excel.encode();
    if (bytes != null) {
      await file.writeAsBytes(bytes);
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'BillEasy Product Import Template',
        text: 'Fill this template and import to BillEasy',
      );
    }
  }

  // ── Pick Excel file ───────────────────────────────────────────────────────
  Future<void> _pickFile() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['xlsx', 'xls'],
    );

    if (result == null || result.files.isEmpty) return;
    final path = result.files.single.path;
    if (path == null) return;

    setState(() {
      _selectedFile = File(path);
      _preview = [];
      _previewing = true;
      _done = false;
      _errors = [];
    });

    await _previewFile(_selectedFile!);
  }

  // ── Preview first 5 rows ──────────────────────────────────────────────────
  Future<void> _previewFile(File file) async {
    try {
      final bytes = await file.readAsBytes();
      final excel = Excel.decodeBytes(bytes);
      final sheetName = excel.tables.containsKey('Products')
          ? 'Products'
          : excel.tables.keys.first;
      final sheet = excel.tables[sheetName];
      if (sheet == null) return;

      final rows = sheet.rows;
      if (rows.length < 2) {
        setState(() {
          _errors = ['File is empty or has no data rows'];
          _previewing = false;
        });
        return;
      }

      final preview = <Map<String, dynamic>>[];
      // Skip header row, show first 5 data rows
      for (var i = 1; i < rows.length && i <= 5; i++) {
        final row = rows[i];
        final name = _cellStr(row, 0);
        if (name.isEmpty) continue;
        preview.add({
          'name': name,
          'selling_price': _cellStr(row, 1),
          'gst_rate': _cellStr(row, 4),
          'stock': _cellStr(row, 5),
          'unit': _cellStr(row, 6),
        });
      }

      setState(() {
        _preview = preview;
        _previewing = false;
      });
    } catch (e) {
      setState(() {
        _errors = ['Could not read file: $e'];
        _previewing = false;
      });
    }
  }

  // ── Import all products ───────────────────────────────────────────────────
  Future<void> _importProducts() async {
    if (_selectedFile == null) return;
    setState(() { _importing = true; _errors = []; });

    try {
      final bytes = await _selectedFile!.readAsBytes();
      final excel = Excel.decodeBytes(bytes);
      final sheet = excel.tables[excel.tables.keys.first];

      if (sheet == null) {
        setState(() { _importing = false; _errors = ['No sheet found']; });
        return;
      }

      final db = await DbHelper.instance.db;
      final rows = sheet.rows;
      int success = 0, skip = 0;
      final errors = <String>[];

      for (var i = 1; i < rows.length; i++) {
        final row = rows[i];
        final name = _cellStr(row, 0).trim();

        // Skip empty rows
        if (name.isEmpty) { skip++; continue; }

        // Parse values with fallbacks
        final sellingPrice = double.tryParse(_cellStr(row, 1)) ?? 0;
        final purchasePrice = double.tryParse(_cellStr(row, 2));
        final mrp = double.tryParse(_cellStr(row, 3));
        final gstRate = double.tryParse(_cellStr(row, 4)) ?? 0;
        final stock = int.tryParse(_cellStr(row, 5)) ?? 0;
        final unit = _cellStr(row, 6).isEmpty ? 'piece' : _cellStr(row, 6);
        final category = _cellStr(row, 7).isEmpty ? 'General' : _cellStr(row, 7);
        final hsnCode = _cellStr(row, 8);
        final lowStockAlert = int.tryParse(_cellStr(row, 9)) ?? 5;
        final barcode = _cellStr(row, 10);
        if (sellingPrice <= 0) {
          errors.add('Row ${i + 1}: "$name" — invalid selling price');
          skip++;
          continue;
        }

        // Check for duplicate — update stock if exists
        final existing = await db.rawQuery(
            "SELECT id FROM products WHERE name = ? AND is_active = 1",
            [name]);

        try {
          if (existing.isNotEmpty) {
            // Update existing product
            await db.update('products', {
              'selling_price': sellingPrice,
              'purchase_price': purchasePrice,
              'mrp': mrp,
              'gst_rate': gstRate,
              'stock': stock,
              'unit': unit,
              'category': category,
              'hsn_code': hsnCode,
              'low_stock_alert': lowStockAlert,
              'barcode': barcode,
            }, where: 'id = ?', whereArgs: [existing.first['id']]);
          } else {
            // Insert new product
            await db.insert('products', {
              'name': name,
              'selling_price': sellingPrice,
              'purchase_price': purchasePrice,
              'mrp': mrp,
              'gst_rate': gstRate,
              'stock': stock,
              'unit': unit,
              'category': category,
              'hsn_code': hsnCode,
              'low_stock_alert': lowStockAlert,
              'barcode': barcode,
              'is_active': 1,
              'created_at': DateTime.now().toIso8601String(),
            });
          }
          success++;
        } catch (e) {
          errors.add('Row ${i + 1}: "$name" — $e');
          skip++;
        }
      }

      setState(() {
        _importing = false;
        _done = true;
        _successCount = success;
        _skipCount = skip;
        _errors = errors;
      });
    } catch (e) {
      setState(() {
        _importing = false;
        _errors = ['Import failed: $e'];
      });
    }
  }

  String _cellStr(List<Data?> row, int index) {
    if (index >= row.length) return '';
    final cell = row[index];
    if (cell == null) return '';
    final val = cell.value;
    if (val == null) return '';
    if (val is TextCellValue) return val.value.toString().trim();
    if (val is IntCellValue) return val.value.toString();
    if (val is DoubleCellValue) return val.value.toString();
    return val.toString().trim();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      appBar: AppBar(
        title: const Text('Import products',
            style: TextStyle(fontWeight: FontWeight.w600)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [

            // ── Step 1: Download template ───────────────────────────
            _StepCard(
              step: '1',
              title: 'Download template',
              subtitle: 'Get the Excel template with correct format',
              color: const Color(0xFFE6F1FB),
              textColor: const Color(0xFF0C447C),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _downloadTemplate,
                      icon: const Icon(Icons.download_rounded, size: 18),
                      label: const Text('Download Excel Template'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: const BorderSide(color: Color(0xFF185FA5)),
                        foregroundColor: const Color(0xFF185FA5),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  // Column guide
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Template columns:',
                            style: TextStyle(
                                fontSize: 12, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        _colGuide('A', 'Product Name *', true),
                        _colGuide('B', 'Selling Price *', true),
                        _colGuide('C', 'Purchase Price', false),
                        _colGuide('D', 'MRP', false),
                        _colGuide('E', 'GST Rate % (0/5/12/18/28)', false),
                        _colGuide('F', 'Stock quantity', false),
                        _colGuide('G', 'Unit (piece/kg/litre...)', false),
                        _colGuide('H', 'Category', false),
                        _colGuide('I', 'HSN Code', false),
                        _colGuide('J', 'Low Stock Alert', false),
                        _colGuide('K', 'Barcode', false),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ── Step 2: Upload file ─────────────────────────────────
            _StepCard(
              step: '2',
              title: 'Upload your Excel file',
              subtitle: 'Select filled .xlsx or .xls file',
              color: const Color(0xFFEAF3DE),
              textColor: const Color(0xFF27500A),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _importing ? null : _pickFile,
                      icon: const Icon(Icons.upload_file_rounded, size: 18),
                      label: Text(_selectedFile == null
                          ? 'Select Excel file'
                          : 'Change file'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF1D9E75),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),

                  // Selected file name
                  if (_selectedFile != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF3DE),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.insert_drive_file_outlined,
                              color: Color(0xFF1D9E75), size: 16),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _selectedFile!.path.split('/').last,
                              style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF27500A),
                                  fontWeight: FontWeight.w500),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // Preview
                  if (_previewing)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: CircularProgressIndicator(),
                    ),
                  if (_preview.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    const Text('Preview (first 5 rows):',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: const Color(0xFFEEEEEE)),
                      ),
                      child: Column(
                        children: _preview.map((p) => Padding(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 8),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(p['name'],
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500)),
                              ),
                              Text(
                                '₹${p['selling_price']} • ${p['stock']} ${p['unit']}',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        )).toList(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // ── Step 3: Import ──────────────────────────────────────
            _StepCard(
              step: '3',
              title: 'Import products',
              subtitle: 'Existing products will be updated, new ones added',
              color: const Color(0xFFFAEEDA),
              textColor: const Color(0xFF633806),
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: _selectedFile == null || _importing
                          ? null
                          : _importProducts,
                      icon: _importing
                          ? const SizedBox(
                          width: 18, height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(_importing
                          ? 'Importing...'
                          : 'Start import'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFBA7517),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Result ─────────────────────────────────────────────
            if (_done) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: const Color(0xFF1D9E75), width: 1.5),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        color: Color(0xFF1D9E75), size: 40),
                    const SizedBox(height: 8),
                    const Text('Import complete!',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _resultBadge('$_successCount imported',
                            const Color(0xFFEAF3DE),
                            const Color(0xFF27500A)),
                        const SizedBox(width: 10),
                        if (_skipCount > 0)
                          _resultBadge('$_skipCount skipped',
                              const Color(0xFFFAEEDA),
                              const Color(0xFF633806)),
                      ],
                    ),
                    if (_errors.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('Warnings:',
                          style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.orange)),
                      ..._errors.map((e) => Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(e,
                            style: const TextStyle(
                                fontSize: 11, color: Colors.orange)),
                      )),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF185FA5),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Go to inventory'),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // Errors before import
            if (_errors.isNotEmpty && !_done)
              Container(
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFAECE7),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Errors:',
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFA32D2D))),
                    ..._errors.map((e) => Text(e,
                        style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFFA32D2D)))),
                  ],
                ),
              ),

            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _colGuide(String col, String desc, bool required) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Container(
            width: 20, height: 16,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: const Color(0xFF185FA5),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(col,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 6),
          Text(desc,
              style: TextStyle(
                  fontSize: 11,
                  color: required
                      ? const Color(0xFF1A1A1A)
                      : Colors.grey[600])),
          if (required)
            const Text(' *',
                style: TextStyle(
                    fontSize: 11, color: Colors.red)),
        ],
      ),
    );
  }

  Widget _resultBadge(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(text,
          style: TextStyle(
              color: fg,
              fontWeight: FontWeight.w600,
              fontSize: 13)),
    );
  }
}

// ─── Step Card ────────────────────────────────────────────────────────────────
class _StepCard extends StatelessWidget {
  final String step, title, subtitle;
  final Color color, textColor;
  final Widget child;

  const _StepCard({
    required this.step,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.textColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Container(
              width: 28, height: 28,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              alignment: Alignment.center,
              child: Text(step,
                  style: TextStyle(
                      color: textColor,
                      fontWeight: FontWeight.w700,
                      fontSize: 13)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w600)),
                  Text(subtitle,
                      style: TextStyle(
                          fontSize: 11, color: Colors.grey[600])),
                ],
              ),
            ),
          ]),
          child,
        ],
      ),
    );
  }
}