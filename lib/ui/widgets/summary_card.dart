import 'package:flutter/material.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/repositories/transaction_repository.dart';

/// Kartu ringkasan:
/// - Angka besar = uang sisa dompet (rekapan bulan-bulan yang sudah
///   lewat) atau total uang keseluruhan.
/// - Tabel panjang = Pemasukan – Pengeluaran – Uang terkini bulan
///   yang dilihat.
class SummaryCard extends StatelessWidget {
  const SummaryCard({
    super.key,
    required this.month,
    required this.headline,
    required this.headlineTitle,
    required this.headlineNote,
    required this.closing,
    required this.onStatTap,
  });

  final MonthlySummary month;

  /// Angka besar (uang sisa dompet / total uang keseluruhan).
  final int headline;
  final String headlineTitle;
  final String headlineNote;
  final MonthClosing? closing;

  /// Dipanggil saat kolom statistik diketuk. null = Uang terkini
  /// (semua).
  final ValueChanged<TxnType?> onStatTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final closingInfo = closing;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_outlined,
                  color: AppColors.muted, size: 18),
              const SizedBox(width: 6),
              Text(
                headlineTitle,
                style: text.bodyMedium?.copyWith(color: AppColors.muted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatRp(headline),
              style: text.headlineMedium?.copyWith(
                color: headline < 0
                    ? AppColors.expense
                    : AppColors.ink,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            headlineNote,
            style: text.bodySmall?.copyWith(
              color: AppColors.muted,
              fontStyle: FontStyle.italic,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          const Divider(height: 1, thickness: 1, color: AppColors.line),
          const SizedBox(height: AppSpacing.sm),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  label: 'Pemasukan',
                  value: '+${formatRp(month.income)}',
                  valueColor: AppColors.income,
                  onTap: () => onStatTap(TxnType.income),
                ),
              ),
              const _VDivider(),
              Expanded(
                child: _Stat(
                  label: 'Pengeluaran',
                  value: '-${formatRp(month.expense)}',
                  valueColor: AppColors.expense,
                  onTap: () => onStatTap(TxnType.expense),
                ),
              ),
              const _VDivider(),
              Expanded(
                child: _Stat(
                  label: 'Uang terkini',
                  value: formatRp(month.balance),
                  valueColor: month.balance < 0
                      ? AppColors.expense
                      : AppColors.ink,
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (closingInfo != null)
            Row(
              children: [
                const Icon(Icons.check_circle_outline,
                    size: 16, color: AppColors.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Ditutup otomatis • sisa ${formatRp(closingInfo.amount)} sudah masuk total',
                    style: text.bodySmall
                        ?.copyWith(color: AppColors.muted),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({
    required this.label,
    required this.value,
    required this.valueColor,
    this.onTap,
  });

  final String label;
  final String value;
  final Color valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: valueColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  label,
                  maxLines: 1,
                  style: text.bodySmall
                      ?.copyWith(color: AppColors.muted),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            value,
            maxLines: 1,
            style: text.titleMedium?.copyWith(
              color: valueColor,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
    final tap = onTap;
    if (tap == null) return content;
    return InkWell(
      onTap: tap,
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: content,
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  const _VDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 40,
      margin:
          const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      color: AppColors.line,
    );
  }
}
