import 'package:flutter_test/flutter_test.dart';
import 'package:rapporto_servizio/config/app_config.dart';
import 'package:rapporto_servizio/models/gara.dart';

void main() {
  test('normalizza gli stati tecnici nelle etichette mostrate dalla app', () {
    expect(
      Gara.statusLabel(RaceStatuses.designationSent),
      RaceStatuses.coveredLabel,
    );

    for (final status in [
      RaceStatuses.sicWinOk,
      RaceStatuses.reportReceived,
      RaceStatuses.completed,
    ]) {
      expect(
        Gara.statusLabel(status),
        RaceStatuses.completed,
        reason: 'Etichetta errata per $status',
      );
    }
  });

  test('mantiene invariati gli stati operativi già leggibili', () {
    expect(
      Gara.statusLabel(RaceStatuses.toManage),
      RaceStatuses.toManage,
    );
    expect(
      Gara.statusLabel(RaceStatuses.inProgress),
      RaceStatuses.inProgress,
    );
    expect(
      Gara.statusLabel(RaceStatuses.cancelled),
      RaceStatuses.cancelled,
    );
  });
}
