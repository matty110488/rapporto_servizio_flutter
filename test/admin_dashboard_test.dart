import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rapporto_servizio/pages/admin_dashboard_page.dart';
import 'package:rapporto_servizio/pages/main_navigation_shell.dart';
import 'package:rapporto_servizio/services/notion_service.dart';

class _FakeNotionService extends NotionService {
  _FakeNotionService(this.rows) : super(databaseId: 'test');

  final List<Map<String, dynamic>> rows;

  @override
  Future<List<Map<String, dynamic>>> fetchGare({
    List<String> additionalDatabaseIds = const [],
    bool forceRefresh = false,
  }) async =>
      rows;
}

Map<String, dynamic> _adminUser() => {
      'id': 'admin-1',
      'properties': {
        'ADMIN': {'checkbox': true},
      },
    };

void main() {
  testWidgets('mostra soltanto gli strumenti amministrativi agli admin',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardPage(
          loggedUser: _adminUser(),
          notionService: _FakeNotionService(const []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Centro di controllo Admin'), findsOneWidget);
    expect(find.text('Strumenti amministrativi'), findsOneWidget);
    expect(find.text('Inventario'), findsOneWidget);
    expect(find.text('Statistiche associazione'), findsOneWidget);
    expect(find.text('Simula il costo di una gara'), findsOneWidget);
    expect(find.text('PANORAMICA OPERATIVA'), findsNothing);
    expect(find.text('Azioni richieste'), findsNothing);
    expect(find.text('Prossime gare'), findsNothing);
    expect(find.text('Designazioni incomplete'), findsNothing);
    expect(find.text('Rapportini da ricevere'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la dashboard admin resta leggibile su mobile', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: AdminDashboardPage(
          loggedUser: _adminUser(),
          notionService: _FakeNotionService(const []),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('PANORAMICA OPERATIVA'), findsNothing);
    expect(find.text('Strumenti amministrativi'), findsOneWidget);
    expect(find.text('Preventivi'), findsOneWidget);
    expect(find.text('Note spese'), findsNothing);
    expect(find.text('Controlla costi e consuntivi'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Altro mostra il Centro Admin solo agli amministratori',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: MorePage(
          loggedUser: _adminUser(),
          onLogout: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Centro di controllo Admin'), findsOneWidget);
    expect(find.text('Inventario apparecchiature'), findsNothing);

    await tester.pumpWidget(
      MaterialApp(
        home: MorePage(
          loggedUser: const {'id': 'user-1', 'properties': <String, dynamic>{}},
          onLogout: () {},
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Centro di controllo Admin'), findsNothing);
    expect(find.text('Inventario apparecchiature'), findsNothing);
  });
}
