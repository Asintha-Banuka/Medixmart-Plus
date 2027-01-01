import 'package:flutter/material.dart';
import '../../models/api_exception.dart';
import '../../services/report_service.dart';

class ReportsScreen extends StatefulWidget {
  final ReportService service;
  final bool showMenuButton;
  final VoidCallback? onOpenDrawer;

  const ReportsScreen({
    super.key,
    required this.service,
    this.showMenuButton = false,
    this.onOpenDrawer,
  });

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool _sales = true;
  bool _loading = false;
  ReportData? _data;
  String? _error;
  int _page = 0;
  static const _pageSize = 25;
  // The initial selection is today's pharmacy calendar date (Sri Lanka).
  late DateTimeRange _range;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    final day = DateTime(now.year, now.month, now.day);
    _range = DateTimeRange(start: day, end: day);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load();
    });
  }

  Future<void> _load() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _data = null;
      _error = null;
      _page = 0;
    });
    try {
      final report = _sales
          ? await widget.service.sales(_range.start, _range.end)
          : await widget.service.stock();
      if (!mounted) return;
      setState(() => _data = report);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Unable to load report. Please retry.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _selectType(bool sales) {
    if (_loading || _sales == sales) return;
    setState(() => _sales = sales);
    _load();
  }

  Future<void> _chooseDates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
      initialDateRange: _range,
      helpText: 'Select sales report dates',
    );
    if (!mounted || range == null) return;
    setState(() => _range = range);
    await _load();
  }

  List<String> get _fields => _sales
      ? ['invoice_number', 'created_at', 'payment_type', 'payment_status',
          'total_amount', 'paid_amount', 'credit_amount']
      : ['name', 'category', 'reorder_level', 'total_stock',
          'sellable_stock', 'low_stock'];

  List<String> get _headers => _sales
      ? ['Invoice', 'Date (UTC)', 'Payment', 'Status', 'Total (LKR)',
          'Paid (LKR)', 'Credit (LKR)']
      : ['Medicine', 'Category', 'Reorder level', 'Physical stock',
          'Sellable stock', 'Low stock'];

  String _cell(String field, dynamic value) {
    if (field == 'low_stock') return value == true ? 'Yes' : 'No';
    if (field == 'created_at' && value is String) {
      final date = DateTime.tryParse(value);
      if (date != null) {
        return date.toUtc().toIso8601String().replaceFirst('T', ' ');
      }
    }
    return value?.toString() ?? '—';
  }

  Widget _totals(ReportData data) {
    final labels = _sales
        ? {'transactions': 'Transactions', 'total_amount': 'Sales (LKR)',
            'paid_amount': 'Paid (LKR)', 'credit_amount': 'Credit (LKR)'}
        : {'medicines': 'Medicines', 'total_stock': 'Physical units',
            'sellable_stock': 'Sellable units', 'low_stock': 'Low-stock items'};
    return Wrap(
      spacing: 12,
      runSpacing: 8,
      children: labels.entries.map((entry) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(entry.value),
              Text(
                data.totals[entry.key]?.toString() ?? '—',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ],
          ),
        ),
      )).toList(),
    );
  }

  Widget _table(ReportData data) {
    if (data.rows.isEmpty) return const Text('No records for this report.');
    final start = _page * _pageSize;
    final pageRows = data.rows.skip(start).take(_pageSize).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: DataTable(
            columns: _headers.map((name) => DataColumn(label: Text(name))).toList(),
            rows: pageRows.map((row) => DataRow(
              cells: _fields.map((field) => DataCell(
                Text(_cell(field, row[field])),
              )).toList(),
            )).toList(),
          ),
        ),
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            IconButton(
              tooltip: 'Previous page',
              onPressed: _page == 0 ? null : () => setState(() => _page--),
              icon: const Icon(Icons.chevron_left),
            ),
            Text('${start + 1}–${start + pageRows.length} of ${data.rows.length}'),
            IconButton(
              tooltip: 'Next page',
              onPressed: start + pageRows.length >= data.rows.length
                  ? null : () => setState(() => _page++),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            if (widget.showMenuButton)
              IconButton(
                tooltip: 'Open navigation menu',
                onPressed: widget.onOpenDrawer,
                icon: const Icon(Icons.menu),
              ),
            Expanded(child: Text('Reports',
                style: Theme.of(context).textTheme.headlineSmall)),
          ]),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ChoiceChip(label: const Text('Sales'), selected: _sales,
                  onSelected: _loading ? null : (_) => _selectType(true)),
              ChoiceChip(label: const Text('Stock'), selected: !_sales,
                  onSelected: _loading ? null : (_) => _selectType(false)),
              if (_sales)
                OutlinedButton.icon(
                  onPressed: _loading ? null : _chooseDates,
                  icon: const Icon(Icons.date_range),
                  label: Text('${ReportService.dateString(_range.start)} – '
                      '${ReportService.dateString(_range.end)}'),
                ),
              IconButton(
                tooltip: 'Refresh report',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null) ...[
            Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
            TextButton(onPressed: _load, child: const Text('Retry')),
          ],
          if (data != null) ...[
            _totals(data),
            const SizedBox(height: 16),
            _table(data),
          ],
        ],
      ),
    );
  }
}
