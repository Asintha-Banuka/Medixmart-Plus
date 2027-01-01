import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:medixmart_app/models/api_exception.dart';
import 'package:medixmart_app/screens/reports/reports_screen.dart';
import 'package:medixmart_app/services/report_service.dart';

class FakeReports implements ReportService {
  int salesCalls = 0;
  int stockCalls = 0;
  bool fail = false;

  @override
  Future<ReportData> sales(DateTime from, DateTime to) async {
    salesCalls++;
    if (fail) {
      throw const ApiException(code: 'NETWORK_ERROR',
          message: 'Server unavailable', statusCode: 0);
    }
    return const ReportData(rows: [], totals: {
      'transactions': 0, 'total_amount': '0.00',
      'paid_amount': '0.00', 'credit_amount': '0.00',
    });
  }

  @override
  Future<ReportData> stock() async {
    stockCalls++;
    return const ReportData(rows: [
      {'name': 'Test medicine', 'category': 'Test category',
        'reorder_level': 5, 'total_stock': 9, 'sellable_stock': 5,
        'low_stock': true},
    ], totals: {
      'medicines': 1, 'total_stock': 9, 'sellable_stock': 5, 'low_stock': 1,
    });
  }
}

void main() {
  test('report data rejects malformed envelopes and formats calendar dates', () {
    expect(() => ReportData.fromResponse({'data': {'rows': []}}),
        throwsA(isA<ApiException>()));
    expect(() => ReportData.fromResponse({'data': {
      'rows': [123], 'totals': <String, dynamic>{},
    }}), throwsA(isA<ApiException>()));
    expect(ReportService.dateString(DateTime(2027, 1, 2)), '2027-01-02');
  });

  testWidgets('loads sales, switches to stock, and refreshes', (tester) async {
    final service = FakeReports();
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: ReportsScreen(service: service),
    )));
    await tester.pumpAndSettle();
    expect(service.salesCalls, 1);
    expect(find.text('No records for this report.'), findsOneWidget);
    await tester.tap(find.text('Stock'));
    await tester.pumpAndSettle();
    expect(service.stockCalls, 1);
    expect(find.text('Test medicine'), findsOneWidget);
    expect(find.text('Yes'), findsOneWidget);
    await tester.tap(find.byTooltip('Refresh report'));
    await tester.pumpAndSettle();
    expect(service.stockCalls, 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shows error and retries without stale data', (tester) async {
    final service = FakeReports()..fail = true;
    await tester.pumpWidget(MaterialApp(home: Scaffold(
      body: ReportsScreen(service: service),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Server unavailable'), findsOneWidget);
    service.fail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(service.salesCalls, 2);
    expect(find.text('Server unavailable'), findsNothing);
    expect(find.text('No records for this report.'), findsOneWidget);
  });
}
