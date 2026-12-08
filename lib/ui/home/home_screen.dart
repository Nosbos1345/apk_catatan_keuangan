import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/format.dart';
import '../../../core/theme/app_theme.dart';
import '../../../data/csv_backup.dart';
import '../../../data/models/plan.dart';
import '../../../data/models/transaction_item.dart';
import '../../../data/report.dart';
import '../../../data/report_pdf.dart';
import '../../../data/repositories/transaction_repository.dart';
import '../history/all_transactions_screen.dart';
import '../settings/settings_screen.dart';
import '../transfer/transfer_sheet.dart';
import '../widgets/add_transaction_sheet.dart';
import '../widgets/category_breakdown.dart';
import '../widgets/month_weeks.dart';
import '../widgets/summary_card.dart';
import '../widgets/transaction_tile.dart';
import '../widgets/trend_card.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, this.wallet});

  /// Kalau diisi, layar hanya menampilkan catatan dompet ini dan
  /// judulnya menjadi `Catatan Keuangan <dompet>`.
  final String? wallet;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _repo = TransactionRepository();
  final _weeksKey = GlobalKey<MonthWeeksSectionState>();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  bool _recapDismissed = false;
  int? _selectedMonthYM;

  Future<_MonthData>? _future;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  void _reload() {
    _recapDismissed = false;
    setState(() {
      _future = _load(_month.year, _month.month);
    });
  }

  Future<_MonthData> _load(int year, int month) async {
    // Sistem otomatis menutup bulan-bulan yang sudah lewat dulu,
    // supaya total keseluruhan selalu mutakhir tanpa tombol manual.
    final autoClosed = await _repo.autoCloseElapsed();
    // Buat transaksi dari jadwal berulang yang sudah jatuh tempo.
    await _repo.runDueRecurring();
    final monthStart = DateTime(year, month);
    final monthEnd = DateTime(year, month + 1);
    final wallet = widget.wallet;
    final results = await Future.wait([
      _repo.summaryByMonth(year, month, wallet: wallet),
      _repo.expenseByCategory(year, month, wallet: wallet),
      _repo.listByMonth(year, month, wallet: wallet),
      _repo.totalsByDay(TxnType.expense, monthStart, monthEnd,
          wallet: wallet),
      _repo.totalsByDay(TxnType.income, monthStart, monthEnd,
          wallet: wallet),
      _repo.savingsTotal(),
      _repo.closingFor(year, month),
      _repo.duePlansNow(),
      _repo.trend(wallet: wallet),
    ]);
    final summary = results[0] as MonthlySummary;
    // Uang sisa dompet = rekapan bulan-bulan yang sudah lewat. Uang
    // bulan ini dihitung terpisah sebagai "uang terkini".
    final walletSisa = wallet == null
        ? null
        : await _repo.walletNetBefore(wallet, monthStart);
    return _MonthData(
      summary: summary,
      categories: results[1] as List<CategoryTotal>,
      items: results[2] as List<TransactionItem>,
      dailyExpense: results[3] as List<DayTotal>,
      dailyIncome: results[4] as List<DayTotal>,
      savingsTotal: results[5] as int,
      closing: results[6] as MonthClosing?,
      duePlans: results[7] as List<PlanItem>,
      trend: results[8] as List<MonthTotal>,
      walletSisa: walletSisa,
      autoClosed: autoClosed.closed,
      autoMoved: autoClosed.moved,
    );
  }

  void _shiftMonth(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
    });
    _reload();
  }

  void _goThisMonth() {
    final now = DateTime.now();
    setState(() => _month = DateTime(now.year, now.month));
    _reload();
  }

  Future<void> _add() async {
    final res = await AddTransactionSheet.show(context, wallet: widget.wallet);
    if (res is! TxnSavedResult) return;
    final result = res.item;
    // Samakan tanggal transaksi dengan bulan yang sedang dilihat
    // kalau user lupa ganti tanggal? Tidak — hormati tanggal pilihan user,
    // lalu pindah ke bulan tanggal itu supaya tidak "hilang".
    await _repo.insert(result);
    if (!mounted) return;
    setState(() {
      _month = DateTime(result.date.year, result.date.month);
    });
    _reload();
  }

  Future<void> _edit(TransactionItem item) async {
    if (item.groupId != null) {
      final hapus = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Transfer antar dompet'),
          content: const Text(
              'Transaksi ini bagian dari transfer. Untuk menjaga saldo '
              'tetap seimbang, transfer tidak bisa diubah satu sisi. '
              'Hapus transfer lalu buat yang baru?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Hapus transfer'),
            ),
          ],
        ),
      );
      if (hapus == true) await _delete(item);
      return;
    }
    final res =
        await AddTransactionSheet.show(context, initial: item);
    if (res == null) return;
    if (res is TxnToBillResult) {
      await _repo.convertToBill(res.item);
      if (!mounted) return;
      _reload();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Dipindahkan ke menu Tagihan'),
            behavior: SnackBarBehavior.floating),
      );
      return;
    }
    if (res is! TxnSavedResult) return;
    final result = res.item;
    await _repo.update(result);
    if (!mounted) return;
    setState(() {
      _month = DateTime(result.date.year, result.date.month);
    });
    _reload();
  }

  Future<void> _delete(TransactionItem item) async {
    if (item.id == null) return;
    await _repo.delete(item.id!);
    _reload();
    if (!mounted) return;
    final isTransfer = item.groupId != null;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(isTransfer
            ? 'Transfer ${formatRp(item.amount)} dihapus'
            : '${item.category} ${formatRp(item.amount)} dihapus'),
        behavior: SnackBarBehavior.floating,
        action: isTransfer
            ? null
            : SnackBarAction(
                label: 'Urungkan',
                onPressed: () async {
                  await _repo.insert(TransactionItem(
                    type: item.type,
                    amount: item.amount,
                    category: item.category,
                    date: item.date,
                    note: item.note,
                    wallet: item.wallet,
                  ));
                  _reload();
                },
              ),
      ),
    );
  }

  /// Buka riwayat tersaring sesuai kolom statistik yang diketuk.
  /// null (Sisa) = semua transaksi bulan yang sedang dilihat.
  Future<void> _openFiltered(TxnType? type) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AllTransactionsScreen(
            month: _month, type: type, wallet: widget.wallet),
      ),
    );
    _reload();
  }

  /// Buka seluruh riwayat dari tombol "Lanjutkan".
  Future<void> _openAll() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AllTransactionsScreen(wallet: widget.wallet),
      ),
    );
    _reload();
  }

  Future<void> _showExportSheet() async {
    final raw = formatMonthYear(_month);    final monthLabel = raw.isEmpty ? raw : raw[0].toUpperCase() + raw.substring(1);
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Text('Backup data (CSV)',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Export bisa dibuka di Excel / Google Sheets.',
                  style: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.muted)),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: Text('Export bulan $monthLabel'),
                onTap: () => Navigator.of(ctx).pop('month'),
              ),
              ListTile(
                leading: const Icon(Icons.archive_outlined),
                title: const Text('Export semua data'),
                onTap: () => Navigator.of(ctx).pop('all'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.file_upload_outlined),
                title: const Text('Import dari file CSV'),
                subtitle: const Text('Duplikat otomatis dilewati',
                    style: TextStyle(color: AppColors.muted)),
                onTap: () => Navigator.of(ctx).pop('import'),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'month':
        await _export(all: false);
      case 'all':
        await _export(all: true);
      case 'import':
        await _import();
    }
  }

  Future<void> _import() async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['csv'],
      );
      if (picked == null) return; // user batal
      final bytes = await picked.readAsBytes();
      if (bytes.isEmpty) return;
      final parsed = parseTransactionsCsv(utf8.decode(bytes));
      if (!mounted) return;
      if (parsed.items.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text(
                  'File tidak dikenali atau tidak ada baris valid'),
              behavior: SnackBarBehavior.floating),
        );
        return;
      }
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Import backup?'),
          content: Text(
              '${parsed.items.length} transaksi valid akan ditambahkan.'
              '${parsed.invalidRows > 0 ? ' ${parsed.invalidRows} baris rusak dilewati.' : ''}'
              ' Data yang sudah ada tidak dihapus.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Import'),
            ),
          ],
        ),
      );
      if (confirm != true || !mounted) return;
      final result = await _repo.importItems(parsed.items);
      _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(
                '${result.inserted} ditambahkan'
                '${result.skipped > 0 ? ', ${result.skipped} duplikat dilewati' : ''}'),
            behavior: SnackBarBehavior.floating),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Gagal mengimpor, coba lagi'),
            behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _showPdfSheet() async {
    final raw = formatMonthYear(_month);
    final monthLabel =
        raw.isEmpty ? raw : raw[0].toUpperCase() + raw.substring(1);
    final choice = await showModalBottomSheet<ReportPeriod>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.md, AppSpacing.sm, AppSpacing.md, AppSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: AppColors.line,
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              Text('Export laporan PDF',
                  style: Theme.of(ctx)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('Ringkasan + rincian transaksi per periode.',
                  style: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppColors.muted)),
              const SizedBox(height: AppSpacing.sm),
              ListTile(
                leading: const Icon(Icons.date_range_outlined),
                title: const Text('Mingguan'),
                subtitle: const Text('Tanggal 1–7 bulan ini'),
                onTap: () =>
                    Navigator.of(ctx).pop(ReportPeriod.weekly),
              ),
              ListTile(
                leading: const Icon(Icons.calendar_month_outlined),
                title: Text('Bulanan ($monthLabel)'),
                subtitle:
                    const Text('Bulan yang sedang ditampilkan'),
                onTap: () =>
                    Navigator.of(ctx).pop(ReportPeriod.monthly),
              ),
              ListTile(
                leading: const Icon(Icons.calendar_view_month_outlined),
                title: Text(
                    'Triwulan (${quarterLabel(_month.year, _month.month)})'),
                subtitle:
                    const Text('Per bulan + rekap 3 bulan'),
                onTap: () =>
                    Navigator.of(ctx).pop(ReportPeriod.quarterly),
              ),
              ListTile(
                leading: const Icon(Icons.calendar_today_outlined),
                title: Text('Tahunan (${_month.year})'),
                subtitle:
                    const Text('Per bulan + rekap 12 bulan'),
                onTap: () =>
                    Navigator.of(ctx).pop(ReportPeriod.yearly),
              ),
            ],
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;
    await _exportPdf(choice);
  }

  Future<void> _exportPdf(ReportPeriod period) async {
    try {
      final now = DateTime.now();
      late final DateTime start;
      late final DateTime end;
      late final String title;
      late final String periodLabel;
      switch (period) {
        case ReportPeriod.weekly:
          final r = weekRange(now);
          start = r.$1;
          end = r.$2;
          title = 'Laporan Mingguan';
          periodLabel =
              '${formatShortDate(start)} – ${formatShortDate(end.subtract(const Duration(days: 1)), withYear: true)}';
        case ReportPeriod.monthly:
          start = DateTime(_month.year, _month.month);
          end = DateTime(_month.year, _month.month + 1);
          title = 'Laporan Bulanan';
          final raw = formatMonthYear(_month);
          periodLabel =
              raw.isEmpty ? raw : raw[0].toUpperCase() + raw.substring(1);
        case ReportPeriod.quarterly:
          final r = quarterRange(_month.year, _month.month);
          start = r.$1;
          end = r.$2;
          title = 'Laporan Triwulan';
          periodLabel = quarterLabel(_month.year, _month.month);
        case ReportPeriod.yearly:
          final r = yearRange(_month.year);
          start = r.$1;
          end = r.$2;
          title = 'Laporan Tahunan';
          periodLabel = 'Tahun ${_month.year}';
      }
      final results = await Future.wait([
        _repo.summaryByRange(start, end, wallet: widget.wallet),
        _repo.expenseByCategoryRange(start, end, wallet: widget.wallet),
        _repo.listByRange(start, end, wallet: widget.wallet),
        _repo.totalsByDay(TxnType.expense, start, end,
            wallet: widget.wallet),
        _repo.totalsByDay(TxnType.income, start, end,
            wallet: widget.wallet),
      ]);
      final monthlySummaries = <MonthlySummary>[];
      final monthLabels = <String>[];
      if (period == ReportPeriod.quarterly ||
          period == ReportPeriod.yearly) {
        var cursor = DateTime(start.year, start.month);
        while (cursor.isBefore(end)) {
          final next = DateTime(cursor.year, cursor.month + 1);
          monthlySummaries.add(
              await _repo.summaryByRange(cursor, next,
                  wallet: widget.wallet));
          final raw = formatMonthYear(cursor);
          monthLabels.add(
              raw.isEmpty ? raw : raw[0].toUpperCase() + raw.substring(1));
          cursor = next;
        }
      }
      final data = ReportData(
        title: title,
        periodLabel: periodLabel,
        summary: results[0] as MonthlySummary,
        categories: results[1] as List<CategoryTotal>,
        transactions: results[2] as List<TransactionItem>,
        dailyExpense: period == ReportPeriod.weekly
            ? results[3] as List<DayTotal>
            : const [],
        dailyIncome: period == ReportPeriod.weekly
            ? results[4] as List<DayTotal>
            : const [],
        monthLabels: monthLabels,
        monthlySummaries: monthlySummaries,
      );
      final bytes = await buildReportPdf(data);
      final name = pdfFileName(
          period, period == ReportPeriod.weekly ? now : _month);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$name');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'application/pdf')],
          subject: name,
          text: '$title ($periodLabel)',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Gagal membuat PDF, coba lagi'),
            behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _export({required bool all}) async {    try {
      final items = all
          ? await _repo.listAll(wallet: widget.wallet)
          : await _repo.listByMonth(_month.year, _month.month,
              wallet: widget.wallet);
      if (items.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
              content: Text('Tidak ada data untuk diekspor'),
              behavior: SnackBarBehavior.floating),
        );
        return;
      }
      final name = all
          ? backupFileName()
          : backupFileName(year: _month.year, month: _month.month);
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$name');
      await file.writeAsString(transactionsToCsv(items));
      final result = await SharePlus.instance.share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'text/csv')],
          subject: name,
          text: 'Backup catatan keuangan ($name)',
        ),
      );
      if (!mounted) return;
      if (result.status == ShareResultStatus.success) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('${items.length} transaksi diekspor'),
              behavior: SnackBarBehavior.floating),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Gagal mengekspor, coba lagi'),
            behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _openTransfer() async {
    final ok = await TransferSheet.show(context);
    if (ok != true) return;
    _reload();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Transfer tersimpan'),
          behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const SettingsScreen()),
    );
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final isThisMonth = _month.year == DateTime.now().year &&
        _month.month == DateTime.now().month;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                widget.wallet == null
                    ? 'Catatan Keuangan'
                    : 'Catatan Keuangan ${widget.wallet}',
                style: text.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800)),
            Text(
                widget.wallet == null
                    ? 'Semua data tersimpan offline di HP'
                    : 'Dompet ${widget.wallet}',
                style:
                    text.bodySmall?.copyWith(color: AppColors.muted)),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Menu lainnya',
            onSelected: (value) {
              if (value == 'pdf') {
                _showPdfSheet();
              } else if (value == 'csv') {
                _showExportSheet();
              } else if (value == 'transfer') {
                _openTransfer();
              } else if (value == 'settings') {
                _openSettings();
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem(
                value: 'pdf',
                child: Row(
                  children: [
                    Icon(Icons.picture_as_pdf_outlined),
                    SizedBox(width: 12),
                    Text('Laporan PDF'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'csv',
                child: Row(
                  children: [
                    Icon(Icons.file_download_outlined),
                    SizedBox(width: 12),
                    Text('Backup data (CSV)'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'transfer',
                child: Row(
                  children: [
                    Icon(Icons.swap_horiz),
                    SizedBox(width: 12),
                    Text('Transfer antar dompet'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'settings',
                child: Row(
                  children: [
                    Icon(Icons.settings_outlined),
                    SizedBox(width: 12),
                    Text('Pengaturan'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: _add,
        icon: const Icon(Icons.add),
        label: const Text('Tambah',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: FutureBuilder<_MonthData>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return _ErrorState(
              message: 'Gagal memuat data.',
              onRetry: _reload,
            );
          }
          final data = snap.data!;
          // Ketuk di mana pun menutup gelembung diagram yang terbuka
          // (ketuk pada batang sendiri dijaga supaya tidak langsung batal).
          return GestureDetector(
            onTap: () => _weeksKey.currentState?.clearSelection(),
            child: RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                4,
                AppSpacing.md,
                96,
              ),
              children: [
                _MonthNavigator(
                  month: _month,
                  showThisMonthButton: !isThisMonth,
                  onPrev: () => _shiftMonth(-1),
                  onNext: () => _shiftMonth(1),
                  onThisMonth: _goThisMonth,
                ),
                const SizedBox(height: AppSpacing.sm),
                for (final plan in data.duePlans)
                  _PlanNotice(key: ValueKey(plan.id), plan: plan),
                if (data.duePlans.isNotEmpty)
                  const SizedBox(height: AppSpacing.sm),
                if (data.autoClosed.isNotEmpty && !_recapDismissed)
                  _RecapNotice(
                    closed: data.autoClosed,
                    moved: data.autoMoved,
                    onDismiss: () =>
                        setState(() => _recapDismissed = true),
                  ),
                if (data.autoClosed.isNotEmpty && !_recapDismissed)
                  const SizedBox(height: AppSpacing.sm),
                SummaryCard(
                  month: data.summary,
                  headline: widget.wallet == null
                      ? data.savingsTotal
                      : data.walletSisa!,
                  headlineTitle: widget.wallet == null
                      ? 'Total uang keseluruhan'
                      : 'Uang sisa dompet',
                  headlineNote: widget.wallet == null
                      ? 'Akumulasi sisa bulan yang sudah ditutup otomatis'
                      : 'Rekapan bulan-bulan yang sudah lewat',
                  closing:
                      widget.wallet == null ? data.closing : null,
                  onStatTap: _openFiltered,
                ),
                const SizedBox(height: AppSpacing.sm),
                MonthWeeksSection(
                  key: _weeksKey,
                  year: _month.year,
                  month: _month.month,
                  daysExpense: data.dailyExpense,
                  daysIncome: data.dailyIncome,
                ),
                const SizedBox(height: AppSpacing.sm),
                CategoryBreakdown(totals: data.categories),
                const SizedBox(height: AppSpacing.sm),

TrendCard(
                  months: data.trend,
                  viewedYear: _selectedMonthYM != null ? _selectedMonthYM!~/100 : 0,
                  viewedMonth: _selectedMonthYM != null ? _selectedMonthYM! % 100 : 1,
                  onSelect: (y, m) {
                    setState(() => _selectedMonthYM = y * 100 + m);
                    _reload();
                  },
                ),
                const SizedBox(height: AppSpacing.md),
                Row(
                  children: [
                    Text('Riwayat transaksi',
                        style: text.titleSmall
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const Spacer(),
                    Text('${data.items.length} item',
                        style: text.bodySmall
                            ?.copyWith(color: AppColors.muted)),
                  ],
                ),
                const SizedBox(height: 8),
                if (data.items.isEmpty)
                  _EmptyState(onAdd: _add)
                else if (data.items.length <= 3)
                  for (final item in data.items)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Dismissible(
                        key: ValueKey(item.id),
                        direction: DismissDirection.endToStart,
                        background: Container(
                          alignment: Alignment.centerRight,
                          padding: const EdgeInsets.only(right: 20),
                          decoration: BoxDecoration(
                            color: AppColors.expense,
                            borderRadius:
                                BorderRadius.circular(AppRadius.md),
                          ),
                          child: const Icon(Icons.delete_outline,
                              color: Colors.white),
                        ),
                        confirmDismiss: (_) async {
                          await _delete(item);
                          return false; // kita handle manual via _reload
                        },
                        child: TransactionTile(
                          item: item,
                          onTap: () => _edit(item),
                        ),
                      ),
                    )
                else
                  SizedBox(
                    height: 244,
                    child: ListView.builder(
                      padding: EdgeInsets.zero,
                      itemCount: data.items.length,
                      itemBuilder: (context, i) {
                        final item = data.items[i];
                        return Padding(
                          padding:
                              const EdgeInsets.only(bottom: 8),
                          child: Dismissible(
                            key: ValueKey(item.id),
                            direction: DismissDirection.endToStart,
                            background: Container(
                              alignment: Alignment.centerRight,
                              padding:
                                  const EdgeInsets.only(right: 20),
                              decoration: BoxDecoration(
                                color: AppColors.expense,
                                borderRadius: BorderRadius.circular(
                                    AppRadius.md),
                              ),
                              child: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.white),
                            ),
                            confirmDismiss: (_) async {
                              await _delete(item);
                              return false;
                            },
                            child: TransactionTile(
                              item: item,
                              onTap: () => _edit(item),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                if (data.items.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Center(
                    child: TextButton.icon(
                      onPressed: _openAll,
                      label: const Text('Lanjutkan'),
                      icon: const Icon(
                          Icons.arrow_downward, size: 18),
                      iconAlignment: IconAlignment.end,
                    ),
                  ),
                ],
              ],
            ),
          ));
        },
      ),
    );
  }
}

class _MonthData {
  const _MonthData({
    required this.summary,
    required this.categories,
    required this.items,
    required this.dailyExpense,
    required this.dailyIncome,
    required this.savingsTotal,
    required this.closing,
    required this.duePlans,
    required this.trend,
    required this.walletSisa,
    required this.autoClosed,
    required this.autoMoved,
  });
  final MonthlySummary summary;
  final List<CategoryTotal> categories;
  final List<TransactionItem> items;

  /// Rincian harian sebulan penuh (diiris per minggu di tampilan).
  final List<DayTotal> dailyExpense;
  final List<DayTotal> dailyIncome;
  final int savingsTotal;
  final MonthClosing? closing;

  /// Rencana yang waktunya hari ini/besok (notif desain H-1).
  final List<PlanItem> duePlans;

  /// Tren 6 bulan terakhir (selalu relatif ke hari ini).
  final List<MonthTotal> trend;

  /// Uang sisa dompet ini (masuk − keluar sepanjang waktu).
  /// null kalau layar tidak dibatasi dompet.
  final int? walletSisa;

  /// Bulan yang baru saja ditutup otomatis pada pemuatan ini,
  /// untuk kartu rekap di layar. Kosong kalau tidak ada.
  final List<MonthClosing> autoClosed;
  final int autoMoved;
}

class _MonthNavigator extends StatelessWidget {
  const _MonthNavigator({
    required this.month,
    required this.showThisMonthButton,
    required this.onPrev,
    required this.onNext,
    required this.onThisMonth,
  });

  final DateTime month;
  final bool showThisMonthButton;
  final VoidCallback onPrev;
  final VoidCallback onNext;
  final VoidCallback onThisMonth;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _NavButton(icon: Icons.chevron_left, onTap: onPrev),
        const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surface,
              border: Border.all(color: AppColors.line),
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              // Kapitalisasi awal bulan, mis. "Oktober 2026"
              _capitalize(formatMonthYear(month)),
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        const SizedBox(width: 8),
        _NavButton(icon: Icons.chevron_right, onTap: onNext),
        if (showThisMonthButton) ...[
          const SizedBox(width: 8),
          TextButton(
            onPressed: onThisMonth,
            child: const Text('Bulan ini'),
          ),
        ],
      ],
    );
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);
}

class _NavButton extends StatelessWidget {
  const _NavButton({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(99),
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border.all(color: AppColors.line),
          shape: BoxShape.circle,
        ),
        child: Icon(icon, color: AppColors.ink),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: const Icon(Icons.receipt_long_outlined,
                  color: AppColors.primary, size: 32),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text('Belum ada catatan bulan ini',
                style:
                    text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(
              'Ketuk Tambah untuk mencatat pemasukan atau pengeluaran pertama.',
              textAlign: TextAlign.center,
              style: text.bodySmall?.copyWith(color: AppColors.muted),
            ),
            const SizedBox(height: AppSpacing.sm),
            OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(Icons.add),
              label: const Text('Catat sekarang'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Notif desain pengingat rencana H-1: hilang sendiri setelah
/// 3 detik, atau langsung lewat tombol silang.
class _PlanNotice extends StatefulWidget {
  const _PlanNotice({super.key, required this.plan});

  final PlanItem plan;

  @override
  State<_PlanNotice> createState() => _PlanNoticeState();
}

class _PlanNoticeState extends State<_PlanNotice> {
  bool _visible = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_visible) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(widget.plan.date.year,
        widget.plan.date.month, widget.plan.date.day);
    final isToday = target == today;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: AppColors.amberSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.notifications_outlined,
                  color: AppColors.amber, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    isToday
                        ? 'Hari ini: ${widget.plan.title}'
                        : 'Besok: ${widget.plan.title}',
                    style: text.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'Siapkan ${formatRp(widget.plan.amount)}',
                    style: text.bodySmall
                        ?.copyWith(color: AppColors.muted),
                  ),
                ],
              ),
            ),
            InkWell(
              onTap: () => setState(() => _visible = false),
              borderRadius: BorderRadius.circular(99),
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(Icons.close,
                    size: 18, color: AppColors.muted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecapNotice extends StatelessWidget {  const _RecapNotice({
    required this.closed,
    required this.moved,
    required this.onDismiss,
  });

  final List<MonthClosing> closed;
  final int moved;
  final VoidCallback onDismiss;

  String _label(MonthClosing c) {
    const names = <String>[
      '', 'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember',
    ];
    return '${names[c.month]} ${c.year}';
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.task_alt_outlined,
                      color: AppColors.primary, size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('Rekap otomatis',
                      style: text.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
                InkWell(
                  onTap: onDismiss,
                  borderRadius: BorderRadius.circular(99),
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close,
                        size: 18, color: AppColors.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final c in closed)
              Padding(
                padding: const EdgeInsets.only(bottom: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text('Sisa ${_label(c)}',
                          style: text.bodyMedium),
                    ),
                    Text(
                      '${c.amount < 0 ? '−' : '+'}${formatRp(c.amount.abs())}',
                      style: text.bodyMedium?.copyWith(
                        color: c.amount < 0
                            ? AppColors.expense
                            : AppColors.income,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            const Divider(height: 16),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Ditambahkan ke total uang keseluruhan',
                    style: text.bodySmall
                        ?.copyWith(color: AppColors.muted),
                  ),
                ),
                Text(
                  '${moved < 0 ? '−' : '+'}${formatRp(moved.abs())}',
                  style: text.titleSmall?.copyWith(
                    color: moved < 0
                        ? AppColors.expense
                        : AppColors.ink,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                size: 48, color: AppColors.expense),
            const SizedBox(height: 12),
            Text(message),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Coba lagi')),
          ],
        ),
      ),
    );
  }
}
