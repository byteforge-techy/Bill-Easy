import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/database/db_helper.dart';
import 'package:excel/excel.dart' hide Border;

class CustomerImportScreen extends StatefulWidget {
  const CustomerImportScreen({super.key});

  @override
  State<CustomerImportScreen> createState() => _CustomerImportScreenState();
}

class _CustomerImportScreenState extends State<CustomerImportScreen> {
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
    final sheet = excel['Customers'];
    excel.setDefaultSheet('Customers');
    if (excel.sheets.containsKey('Sheet1')) {
      excel.delete('Sheet1');
    }

    final headers = ['Customer Name', 'Mobile', 'Address'];
    for (var i = 0; i < headers.length; i++) {
      final cell = sheet.cell(
          CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0));
      cell.value = TextCellValue(headers[i]);
      cell.cellStyle = CellStyle(bold: true);
    }

    final samples = [
      ['Ramesh Patel', '9876543210', 'Shop no 4, Maninagar'],
      ['Suresh Shah', '9825011223', 'Near bus stand'],
      ['Kiran Mehta', '9737422110', ''],
      ['Walk-in Regular', '', ''],
    ];
    for (var r = 0; r < samples.length; r++) {
      for (var c = 0; c < samples[r].length; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r + 1))
            .value = TextCellValue(samples[r][c]);
      }
    }

    sheet.setColumnWidth(0, 25);
    sheet.setColumnWidth(1, 16);
    sheet.setColumnWidth(2, 30);

    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/BillEasy_Customers_Template.xlsx');
    final bytes = excel.encode();
    if (bytes != null) {
      await file.writeAsBytes(bytes);
      await Share.shareXFiles(
        [XFile(file.path)],
        subject: 'BillEasy Customer Import Template',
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
      final sheetName = excel.tables.containsKey('Customers')
          ? 'Customers'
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
      for (var i = 1; i < rows.length && i <= 5; i++) {
        final row = rows[i];
        final name = _cellStr(row, 0);
        if (name.isEmpty) continue;
        preview.add({'name': name, 'mobile': _cleanMobile(_cellStr(row, 1))});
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

  // ── Import all customers ──────────────────────────────────────────────────
  Future<void> _importCustomers() async {
    if (_selectedFile == null) return;
    setState(() {
      _importing = true;
      _errors = [];
    });

    try {
      final bytes = await _selectedFile!.readAsBytes();
      final excel = Excel.decodeBytes(bytes);
      final sheetName = excel.tables.containsKey('Customers')
          ? 'Customers'
          : excel.tables.keys.first;
      final sheet = excel.tables[sheetName];

      if (sheet == null) {
        setState(() {
          _importing = false;
          _errors = ['No sheet found'];
        });
        return;
      }

      final db = await DbHelper.instance.db;
      final rows = sheet.rows;
      int success = 0, skip = 0;
      final errors = <String>[];

      for (var i = 1; i < rows.length; i++) {
        final row = rows[i];
        final name = _cellStr(row, 0).trim();

        // Skip rows with no name.
        if (name.isEmpty) {
          skip++;
          continue;
        }

        final mobile = _cleanMobile(_cellStr(row, 1));
        final address = _cellStr(row, 2).trim();

        try {
          // Dedupe by mobile — skip if a customer with this mobile exists.
          if (mobile.isNotEmpty) {
            final existing = await db.rawQuery(
                "SELECT id FROM customers WHERE mobile = ?", [mobile]);
            if (existing.isNotEmpty) {
              errors.add('Row ${i + 1}: "$name" — mobile already exists, skipped');
              skip++;
              continue;
            }
          }

          await db.insert('customers', {
            'name': name,
            'mobile': mobile,
            'address': address,
            'total_due': 0,
            'created_at': DateTime.now().toIso8601String(),
          });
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

  // Light normalisation so Excel numeric/spaced mobiles dedupe correctly.
  String _cleanMobile(String raw) {
    var m = raw.replaceAll(RegExp(r'[\s\-()]'), '');
    if (m.endsWith('.0')) m = m.substring(0, m.length - 2);
    return m;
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
        title: const Text('Import customers',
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
                        _colGuide('A', 'Customer Name *', true),
                        _colGuide('B', 'Mobile', false),
                        _colGuide('C', 'Address', false),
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
                        children: _preview
                            .map((p) => Padding(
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
                                p['mobile'].toString().isEmpty
                                    ? '—'
                                    : p['mobile'],
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Colors.grey[600]),
                              ),
                            ],
                          ),
                        ))
                            .toList(),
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
              title: 'Import customers',
              subtitle: 'New customers added; existing mobiles are skipped',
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
                          : _importCustomers,
                      icon: _importing
                          ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_circle_outline, size: 18),
                      label: Text(_importing ? 'Importing...' : 'Start import'),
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
                  border:
                  Border.all(color: const Color(0xFF1D9E75), width: 1.5),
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
                            const Color(0xFFEAF3DE), const Color(0xFF27500A)),
                        const SizedBox(width: 10),
                        if (_skipCount > 0)
                          _resultBadge('$_skipCount skipped',
                              const Color(0xFFFAEEDA), const Color(0xFF633806)),
                      ],
                    ),
                    if (_errors.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('Notes:',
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
                        child: const Text('Go to customers'),
                      ),
                    ),
                  ],
                ),
              ),
            ],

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
                            fontSize: 11, color: Color(0xFFA32D2D)))),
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
            width: 20,
            height: 16,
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
                style: TextStyle(fontSize: 11, color: Colors.red)),
        ],
      ),
    );
  }

  Widget _resultBadge(String text, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration:
      BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(text,
          style: TextStyle(
              color: fg, fontWeight: FontWeight.w600, fontSize: 13)),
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
              width: 28,
              height: 28,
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
                      style:
                      TextStyle(fontSize: 11, color: Colors.grey[600])),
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