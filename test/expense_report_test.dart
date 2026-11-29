import 'package:flutter_test/flutter_test.dart';
import 'package:rapporto_servizio/models/expense_report.dart';

void main() {
  test('parses an expense estimate snapshot', () {
    final report = ExpenseReportSnapshot.fromJson({
      'racePageId': 'race-1',
      'tariffVersion': 'ficr-2026',
      'total': 123.45,
      'requiresManualReview': true,
      'warnings': ['Verificare Rally'],
      'race': {
        'title': 'Gara test',
        'sport': 'Rally',
        'startDate': '2026-08-01',
        'endDate': '2026-08-02',
        'location': 'Sondrio',
      },
      'totalsByCategory': {'personnel': 100, 'travel': 23.45},
      'lines': [
        {
          'category': 'personnel',
          'label': 'Indennità ordinaria',
          'date': '2026-08-01',
          'quantity': 5,
          'unit': 'ore',
          'amount': 36,
        },
      ],
    });

    expect(report.title, 'Gara test');
    expect(report.total, 123.45);
    expect(report.requiresManualReview, isTrue);
    expect(report.lines.single.amount, 36);
  });
}
