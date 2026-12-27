import 'package:material_ui/material_ui.dart';

import '../models/finance_models.dart';
import '../state/finance_store.dart';
import '../utils/formatters.dart';
import '../widgets/debt_sheets.dart';

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key, required this.store});

  final FinanceStore store;

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  DebtType? _filter;
  bool _showSettled = true;

  Future<void> _confirmDelete(DebtRecord d) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Hapus catatan hutang?'),
        content: Text('Catatan dengan ${d.personName} akan dihapus.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Batal'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFDC2626),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true) await widget.store.deleteDebt(d.id);
  }

  @override
  Widget build(BuildContext context) {
    final debts = widget.store.debts.where((d) {
      if (_filter != null && d.type != _filter) return false;
      if (!_showSettled && d.isSettled) return false;
      return true;
    }).toList();

    return CustomScrollView(
      slivers: [
        const SliverAppBar(
          pinned: true,
          backgroundColor: Color(0xFFF5F7FA),
          surfaceTintColor: Colors.transparent,
          title: Text(
            'Hutang & Piutang',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 22,
              color: Color(0xFF0F172A),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _DebtSummaryCard(
                        title: 'Hutang Saya',
                        subtitle: 'Harus dibayar',
                        amount: widget.store.totalRemainingOwe,
                        color: const Color(0xFFDC2626),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _DebtSummaryCard(
                        title: 'Piutang',
                        subtitle: 'Akan diterima',
                        amount: widget.store.totalRemainingOwedToMe,
                        color: const Color(0xFF16A34A),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            ChoiceChip(
                              label: const Text('Semua'),
                              selected: _filter == null,
                              onSelected: (_) => setState(() => _filter = null),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Hutang Saya'),
                              selected: _filter == DebtType.owe,
                              onSelected: (_) =>
                                  setState(() => _filter = DebtType.owe),
                            ),
                            const SizedBox(width: 8),
                            ChoiceChip(
                              label: const Text('Piutang'),
                              selected: _filter == DebtType.owedToMe,
                              onSelected: (_) =>
                                  setState(() => _filter = DebtType.owedToMe),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: _showSettled
                          ? 'Sembunyikan yang lunas'
                          : 'Tampilkan yang lunas',
                      onPressed: () =>
                          setState(() => _showSettled = !_showSettled),
                      icon: Icon(
                        _showSettled
                            ? Icons.visibility_rounded
                            : Icons.visibility_off_rounded,
                        color: const Color(0xFF475569),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (debts.isEmpty)
          SliverFillRemaining(
            hasScrollBody: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F766E).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(
                      Icons.handshake_rounded,
                      size: 34,
                      color: Color(0xFF0F766E),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Belum ada catatan hutang / piutang',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Catat pinjaman atau piutang agar cicilan dan tanggal jatuh temponya mudah dipantau.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF64748B), height: 1.4),
                  ),
                ],
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
            sliver: SliverList.separated(
              itemCount: debts.length,
              separatorBuilder: (context, index) => const SizedBox(height: 12),
              itemBuilder: (ctx, i) {
                final d = debts[i];
                final isOwe = d.type == DebtType.owe;
                final accent = d.isSettled
                    ? const Color(0xFF64748B)
                    : (isOwe
                        ? const Color(0xFFDC2626)
                        : const Color(0xFF16A34A));

                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: d.isOverdue
                          ? const Color(0xFFFCA5A5)
                          : const Color(0xFFE2E8F0),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              isOwe
                                  ? Icons.arrow_upward_rounded
                                  : Icons.arrow_downward_rounded,
                              color: accent,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        d.personName,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 15.5,
                                          color: Color(0xFF0F172A),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: d.isSettled
                                            ? const Color(0xFFDCFCE7)
                                            : accent.withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(99),
                                      ),
                                      child: Text(
                                        d.isSettled
                                            ? 'Lunas'
                                            : (isOwe ? 'Hutang' : 'Piutang'),
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: d.isSettled
                                              ? const Color(0xFF15803D)
                                              : accent,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                if (d.note.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    d.note,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      color: Color(0xFF64748B),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Sisa Tagihan',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              Text(
                                IdFormatters.rupiah(d.remainingAmount),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              const Text(
                                'Total Awal',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF64748B),
                                ),
                              ),
                              Text(
                                IdFormatters.rupiah(d.totalAmount),
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF334155),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: d.progress,
                          minHeight: 7,
                          backgroundColor: const Color(0xFFE2E8F0),
                          valueColor: AlwaysStoppedAnimation<Color>(
                            d.isSettled ? const Color(0xFF16A34A) : accent,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Terbayar ${(d.progress * 100).toStringAsFixed(0)}% (${IdFormatters.compactRupiah(d.paidAmount)})',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF64748B),
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (d.dueDate != null)
                            Text(
                              d.isOverdue
                                  ? 'Lewat tempo: ${IdFormatters.shortDate(d.dueDate!)}'
                                  : 'Tempo: ${IdFormatters.shortDate(d.dueDate!)}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: d.isOverdue
                                    ? const Color(0xFFDC2626)
                                    : const Color(0xFF64748B),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          if (!d.isSettled)
                            Expanded(
                              child: FilledButton.tonalIcon(
                                onPressed: () => showDebtPaymentSheet(
                                  context,
                                  store: widget.store,
                                  record: d,
                                ),
                                icon: const Icon(Icons.payments_rounded, size: 17),
                                label: Text(
                                  isOwe ? 'Bayar / Cicil' : 'Terima Bayar',
                                ),
                              ),
                            ),
                          if (!d.isSettled) const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Ubah',
                            onPressed: () => showDebtFormSheet(
                              context,
                              store: widget.store,
                              existing: d,
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 19),
                          ),
                          IconButton(
                            tooltip: 'Hapus',
                            onPressed: () => _confirmDelete(d),
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 19,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _DebtSummaryCard extends StatelessWidget {
  const _DebtSummaryCard({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.color,
  });

  final String title;
  final String subtitle;
  final int amount;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF0F172A),
            ),
          ),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
          const SizedBox(height: 8),
          Text(
            IdFormatters.rupiah(amount),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
