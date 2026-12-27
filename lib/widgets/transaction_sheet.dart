import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/finance_models.dart';
import '../state/finance_store.dart';
import '../utils/formatters.dart';
import '../utils/receipt_parser.dart';
import 'receipt_scanner_sheet.dart';

Future<void> showTransactionSheet(
  BuildContext context, {
  required FinanceStore store,
  FinanceTransaction? existing,
  ParsedReceipt? prefillReceipt,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _TransactionSheetBody(
      store: store,
      existing: existing,
      prefillReceipt: prefillReceipt,
    ),
  );
}

class _TransactionSheetBody extends StatefulWidget {
  const _TransactionSheetBody({
    required this.store,
    this.existing,
    this.prefillReceipt,
  });

  final FinanceStore store;
  final FinanceTransaction? existing;
  final ParsedReceipt? prefillReceipt;

  @override
  State<_TransactionSheetBody> createState() => _TransactionSheetBodyState();
}

class _TransactionSheetBodyState extends State<_TransactionSheetBody> {
  late TransactionType _type;
  late String _categoryId;
  late DateTime _date;
  late final TextEditingController _amountCtrl;
  late final TextEditingController _noteCtrl;
  String _merchant = '';
  String? _error;

  static const List<int> _quickAmounts = [10000, 25000, 50000, 100000, 250000];

  @override
  void initState() {
    super.initState();
    final tx = widget.existing;
    final receipt = widget.prefillReceipt;
    _type = tx?.type ?? TransactionType.expense;
    _categoryId = tx?.categoryId ??
        receipt?.suggestedCategoryId ??
        FinanceCategories.forType(_type).first.id;
    _date = tx?.date ?? receipt?.date ?? DateTime.now();
    _merchant = tx?.merchant ?? receipt?.merchant ?? '';

    final initialAmount = tx?.amount ?? receipt?.amount ?? 0;
    _amountCtrl = TextEditingController(
      text: initialAmount > 0 ? IdFormatters.digitsWithDots(initialAmount) : '',
    );
    _noteCtrl = TextEditingController(
      text: tx?.note ??
          (receipt?.merchant != null ? '${receipt!.merchant} (Baca Nota)' : ''),
    );
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  void _setType(TransactionType next) {
    if (_type == next) return;
    setState(() {
      _type = next;
      _categoryId = FinanceCategories.forType(next).first.id;
    });
  }

  void _onAmountChanged(String raw) {
    final parsed = IdFormatters.parseRupiahInput(raw);
    final formatted = parsed > 0 ? IdFormatters.digitsWithDots(parsed) : '';
    if (formatted != raw) {
      _amountCtrl.value = TextEditingValue(
        text: formatted,
        selection: TextSelection.collapsed(offset: formatted.length),
      );
    }
    if (_error != null) {
      setState(() => _error = null);
    }
  }

  Future<void> _openReceiptScanner() async {
    final parsed = await showReceiptScannerSheet(context);
    if (parsed == null || !mounted) return;
    setState(() {
      _type = TransactionType.expense;
      _categoryId = parsed.suggestedCategoryId;
      if (parsed.date != null) _date = parsed.date!;
      if (parsed.amount != null && parsed.amount! > 0) {
        final formatted = IdFormatters.digitsWithDots(parsed.amount!);
        _amountCtrl.value = TextEditingValue(
          text: formatted,
          selection: TextSelection.collapsed(offset: formatted.length),
        );
      }
      if (parsed.merchant != null && parsed.merchant!.isNotEmpty) {
        _merchant = parsed.merchant!;
        _noteCtrl.text = '${parsed.merchant!} (Baca Nota)';
      }
      _error = null;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked != null) {
      setState(() {
        _date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          _date.hour,
          _date.minute,
        );
      });
    }
  }

  Future<void> _submit() async {
    final amount = IdFormatters.parseRupiahInput(_amountCtrl.text);
    if (amount <= 0) {
      setState(() => _error = 'Masukkan nominal lebih dari Rp 0');
      return;
    }

    if (widget.existing != null) {
      await widget.store.updateTransaction(
        widget.existing!.copyWith(
          type: _type,
          amount: amount,
          categoryId: _categoryId,
          date: _date,
          note: _noteCtrl.text.trim(),
          merchant: _merchant,
        ),
      );
    } else {
      await widget.store.addTransaction(
        type: _type,
        amount: amount,
        categoryId: _categoryId,
        date: _date,
        note: _noteCtrl.text.trim(),
        merchant: _merchant,
      );
    }

    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final categories = FinanceCategories.forType(_type);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFCBD5E1),
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.existing == null
                      ? 'Catat Transaksi Harian'
                      : 'Ubah Transaksi',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF0F172A),
                  ),
                ),
                if (widget.existing == null)
                  FilledButton.tonalIcon(
                    onPressed: _openReceiptScanner,
                    icon: const Icon(Icons.document_scanner_rounded, size: 16),
                    label: const Text(
                      'Baca Nota',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _TypeTabButton(
                    label: 'Pengeluaran',
                    selected: _type == TransactionType.expense,
                    activeColor: const Color(0xFFDC2626),
                    onTap: () => _setType(TransactionType.expense),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _TypeTabButton(
                    label: 'Pemasukan',
                    selected: _type == TransactionType.income,
                    activeColor: const Color(0xFF16A34A),
                    onTap: () => _setType(TransactionType.income),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _amountCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              onChanged: _onAmountChanged,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: Color(0xFF0F172A),
              ),
              decoration: InputDecoration(
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(left: 16, right: 6),
                  child: Text(
                    'Rp',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF64748B),
                    ),
                  ),
                ),
                prefixIconConstraints: const BoxConstraints(
                  minWidth: 0,
                  minHeight: 0,
                ),
                hintText: '0',
                errorText: _error,
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _quickAmounts.map((val) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ActionChip(
                      label: Text(
                        IdFormatters.compactRupiah(val),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 12.5,
                        ),
                      ),
                      backgroundColor: const Color(0xFFF1F5F9),
                      side: BorderSide.none,
                      onPressed: () {
                        final formatted = IdFormatters.digitsWithDots(val);
                        _amountCtrl.value = TextEditingValue(
                          text: formatted,
                          selection: TextSelection.collapsed(
                            offset: formatted.length,
                          ),
                        );
                        setState(() => _error = null);
                      },
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Kategori',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Color(0xFF475569),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: categories.map((cat) {
                final selected = cat.id == _categoryId;
                return ChoiceChip(
                  selected: selected,
                  showCheckmark: false,
                  avatar: Icon(
                    cat.icon,
                    size: 16,
                    color: selected ? Colors.white : cat.color,
                  ),
                  label: Text(cat.label),
                  labelStyle: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : const Color(0xFF1E293B),
                  ),
                  selectedColor: cat.color,
                  backgroundColor: const Color(0xFFF8FAFC),
                  side: BorderSide(
                    color: selected ? cat.color : const Color(0xFFE2E8F0),
                  ),
                  onSelected: (_) => setState(() => _categoryId = cat.id),
                );
              }).toList(),
            ),
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: _pickDate,
              icon: const Icon(Icons.calendar_today_rounded, size: 16),
              label: Text(IdFormatters.shortDate(_date)),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                side: const BorderSide(color: Color(0xFFE2E8F0)),
                foregroundColor: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _noteCtrl,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Catatan / Nama Toko (opsional)',
                hintText: 'Contoh: Indomaret, Nasi goreng, token listrik...',
                filled: true,
                fillColor: const Color(0xFFF8FAFC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                ),
              ),
            ),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: _submit,
              style: FilledButton.styleFrom(
                backgroundColor: _type == TransactionType.expense
                    ? const Color(0xFFDC2626)
                    : const Color(0xFF16A34A),
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                widget.existing == null
                    ? 'Simpan Transaksi (${widget.store.familyRole})'
                    : 'Simpan Perubahan',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TypeTabButton extends StatelessWidget {
  const _TypeTabButton({
    required this.label,
    required this.selected,
    required this.activeColor,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final Color activeColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected
              ? activeColor.withValues(alpha: 0.12)
              : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? activeColor : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: selected ? activeColor : const Color(0xFF64748B),
            ),
          ),
        ),
      ),
    );
  }
}
