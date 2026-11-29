import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapporto_servizio/widgets/apparecchiatura_form.dart';

void main() {
  testWidgets('per più giornate permette apparecchiature diverse',
      (tester) async {
    final key = GlobalKey<ApparecchiaturaFormState>();
    final dates = [DateTime(2026, 7, 18), DateTime(2026, 7, 19)];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ApparecchiaturaForm(key: key, dates: dates),
          ),
        ),
      ),
    );

    expect(
      find.text(
        'Le apparecchiature sono state le stesse per tutte le giornate?',
      ),
      findsOneWidget,
    );

    await tester.tap(find.text('No'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('equipment-day-2026-07-18')), findsOne);
    expect(find.byKey(const ValueKey('equipment-day-2026-07-19')), findsOne);
    expect(
      key.currentState!.getData(),
      orderedEquals([
        containsPair('date', '2026-07-18'),
        containsPair('date', '2026-07-19'),
      ]),
    );
    expect(
      key.currentState!.getData().every(
            (row) => row['sameForAllDays'] == false,
          ),
      isTrue,
    );
  });

  testWidgets('ripristina una bozza con apparecchiature giorno per giorno',
      (tester) async {
    final key = GlobalKey<ApparecchiaturaFormState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ApparecchiaturaForm(
              key: key,
              dates: [DateTime(2026, 7, 18), DateTime(2026, 7, 19)],
            ),
          ),
        ),
      ),
    );

    key.currentState!.applySavedData([
      {
        'guidedMode': true,
        'sameForAllDays': false,
        'date': '2026-07-18',
        'tabellone': 'SI',
        'tabelloneNumero': '2',
      },
      {
        'guidedMode': true,
        'sameForAllDays': false,
        'date': '2026-07-19',
        'IDcam': 'SI',
        'IDcamNumero': '3',
      },
    ]);
    await tester.pump();

    final rows = key.currentState!.getData();
    expect(rows[0]['tabellone'], 'SI');
    expect(rows[0]['tabelloneNumero'], '2');
    expect(rows[1]['IDcam'], 'SI');
    expect(rows[1]['IDcamNumero'], '3');
  });

  testWidgets('una sola giornata mantiene il modulo compatto', (tester) async {
    final key = GlobalKey<ApparecchiaturaFormState>();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ApparecchiaturaForm(
              key: key,
              dates: [DateTime(2026, 7, 18)],
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('same-equipment-all-days')), findsNothing);
    expect(key.currentState!.getData().single['sameForAllDays'], isTrue);
  });
}
