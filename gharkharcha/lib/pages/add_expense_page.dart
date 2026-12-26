import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/expense_model.dart';
import '../services/expense_service.dart';
import '../services/voice_service.dart';
import '../services/ocr_service.dart';

class AddExpensePage extends StatefulWidget {
  const AddExpensePage({super.key});

  @override
  State<AddExpensePage> createState() => _AddExpensePageState();
}

class _AddExpensePageState extends State<AddExpensePage> {
  final _formKey    = GlobalKey<FormState>();
  final _remarkCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();

  final _expenseService = ExpenseService();
  final _voiceService   = VoiceService();
  final _ocrService     = OcrService();

  bool _listening  = false;
  bool _scanning   = false;
  bool _saving     = false;

  InputSource _lastSource = InputSource.manual;

  @override
  void dispose() {
    _remarkCtrl.dispose();
    _amountCtrl.dispose();
    _voiceService.cancelListening();
    _ocrService.dispose();
    super.dispose();
  }


  Future<void> _toggleVoice() async {
    if (_listening) {
      await _voiceService.stopListening();
      setState(() => _listening = false);
      return;
    }

    final ok = await _voiceService.initialize();
    if (!ok) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Microphone not available')),
      );
      return;
    }

    setState(() {
      _listening   = true;
      _lastSource  = InputSource.voice;
    });

    await _voiceService.startListening(
      onResult: (text, isFinal) {
        if (!mounted) return;
        _remarkCtrl.text      = text;
        _remarkCtrl.selection = TextSelection.collapsed(offset: text.length);

        if (_amountCtrl.text.isEmpty) {
          final match = RegExp(r'\d+(\.\d+)?').firstMatch(text);
          if (match != null) _amountCtrl.text = match.group(0)!;
        }

        if (isFinal) setState(() => _listening = false);
      },
    );
  }


  Future<void> _scanBill({required bool fromCamera}) async {
    setState(() => _scanning = true);

    final result = await _ocrService.scanBill(fromCamera: fromCamera);

    if (!mounted) return;
    setState(() => _scanning = false);

    if (result == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No text found on image')),
      );
      return;
    }

    setState(() => _lastSource = InputSource.ocr);

    _remarkCtrl.text      = result.fullText;
    _remarkCtrl.selection = TextSelection.collapsed(offset: result.fullText.length);

    if (_amountCtrl.text.isEmpty && result.amount != null) {
      _amountCtrl.text = result.amount!.toStringAsFixed(
        result.amount! % 1 == 0 ? 0 : 2,
      );
    }
  }

  void _showScanOptions() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Take a photo'),
              onTap: () {
                Navigator.pop(context);
                _scanBill(fromCamera: true);
              },
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Choose from gallery'),
              onTap: () {
                Navigator.pop(context);
                _scanBill(fromCamera: false);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }


  Future<void> _saveExpense() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);

    await _expenseService.addExpense(
      ExpenseModel(
        id:          DateTime.now().millisecondsSinceEpoch.toString(),
        amount:      double.parse(_amountCtrl.text.trim()),
        remark:      _remarkCtrl.text.trim(),
        category:    'Other',
        expenseDate: DateTime.now(),
        scope:       ExpenseScope.personal,
        inputSource: _lastSource,
      ),
    );

    if (!mounted) return;
    setState(() {
      _saving     = false;
      _lastSource = InputSource.manual;
    });
    _remarkCtrl.clear();
    _amountCtrl.clear();

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Expense saved'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Add Expense'),
        backgroundColor: const Color(0xFF2E7D32),
        foregroundColor: Colors.white,
        elevation: 0,
      ),
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [

                const Text('Description'),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _remarkCtrl,
                        maxLines: 2,
                        minLines: 1,
                        decoration: InputDecoration(
                          hintText: _listening
                              ? 'Listening...'
                              : 'e.g. Aalu kineko, Bus fare',
                          border: const OutlineInputBorder(),
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? 'Enter a description'
                            : null,
                      ),
                    ),
                    const SizedBox(width: 8),

                    IconButton(
                      onPressed: _scanning ? null : _toggleVoice,
                      icon: Icon(
                        _listening ? Icons.stop : Icons.mic,
                        color: _listening ? Colors.red : Colors.grey.shade600,
                        size: 26,
                      ),
                      tooltip: _listening ? 'Stop' : 'Speak',
                    ),

                    _scanning
                        ? const SizedBox(
                            width: 24,
                            height: 24,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : IconButton(
                            onPressed: _listening ? null : _showScanOptions,
                            icon: Icon(
                              Icons.document_scanner_outlined,
                              color: Colors.grey.shade600,
                              size: 26,
                            ),
                            tooltip: 'Scan bill',
                          ),
                  ],
                ),

                if (_lastSource == InputSource.ocr)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Icon(Icons.check_circle_outline,
                            size: 14, color: Colors.green.shade700),
                        const SizedBox(width: 4),
                        Text(
                          'Filled from scanned bill',
                          style: TextStyle(
                              fontSize: 12, color: Colors.green.shade700),
                        ),
                      ],
                    ),
                  ),

                const SizedBox(height: 20),

                const Text('Amount (Rs.)'),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _amountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [
                    FilteringTextInputFormatter.allow(
                        RegExp(r'^\d*\.?\d{0,2}')),
                  ],
                  decoration: const InputDecoration(
                    hintText: '0',
                    prefixText: 'Rs. ',
                    border: OutlineInputBorder(),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter an amount';
                    final val = double.tryParse(v.trim());
                    if (val == null || val <= 0) return 'Enter a valid amount';
                    return null;
                  },
                ),

                const SizedBox(height: 28),

                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: (_saving || _scanning) ? null : _saveExpense,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF2E7D32),
                      foregroundColor: Colors.white,
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Save'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
