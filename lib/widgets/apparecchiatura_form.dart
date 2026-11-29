import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../utils/italian_date_formatter.dart';

class ApparecchiaturaForm extends StatefulWidget {
  const ApparecchiaturaForm({
    super.key,
    this.dates = const [],
  });

  final List<DateTime> dates;

  @override
  ApparecchiaturaFormState createState() => ApparecchiaturaFormState();
}

class ApparecchiaturaFormState extends State<ApparecchiaturaForm> {
  static const Set<String> _legacyTabelloniDevices = {
    'alge',
    'microtab',
    'micrograph',
    'semaforo',
    'hiclock',
    'startclock',
  };

  int _revision = 0;
  bool _sameForAllDays = true;
  _EquipmentValues _shared = _EquipmentValues();
  final Map<String, _EquipmentValues> _daily = {};

  @override
  void initState() {
    super.initState();
    _syncDailyValues();
  }

  @override
  void didUpdateWidget(covariant ApparecchiaturaForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldDates = oldWidget.dates.map(_isoDate).join(',');
    final newDates = widget.dates.map(_isoDate).join(',');
    if (oldDates != newDates) {
      _syncDailyValues();
      _revision++;
    }
  }

  List<Map<String, dynamic>> getData() {
    if (widget.dates.length <= 1 || _sameForAllDays) {
      return [
        _shared.toMap(
          sameForAllDays: true,
          date: widget.dates.length == 1 ? _isoDate(widget.dates.first) : null,
        ),
      ];
    }

    return widget.dates.map((date) {
      final dateKey = _isoDate(date);
      return (_daily[dateKey] ?? _shared).toMap(
        sameForAllDays: false,
        date: dateKey,
      );
    }).toList();
  }

  void applySavedData(List<dynamic> savedRows) {
    setState(() {
      _resetState();
      if (savedRows.isEmpty) {
        _syncDailyValues();
        _revision++;
        return;
      }

      final guidedRows = savedRows
          .whereType<Map>()
          .where((row) => row['guidedMode'] == true)
          .toList();
      final hasDailyRows = guidedRows.any(
        (row) => row['sameForAllDays'] == false || _rowDate(row).isNotEmpty,
      );

      if (hasDailyRows && guidedRows.length > 1) {
        _sameForAllDays = false;
        for (final row in guidedRows) {
          final date = _rowDate(row);
          if (date.isEmpty) continue;
          _daily[date] = _EquipmentValues.fromGuided(row);
        }
        if (_daily.isNotEmpty) {
          _shared = _daily.values.first.copy();
        }
      } else {
        final first = savedRows.first;
        if (first is Map && first['guidedMode'] == true) {
          _sameForAllDays = first['sameForAllDays'] != false;
          _shared = _EquipmentValues.fromGuided(first);
          final date = _rowDate(first);
          if (!_sameForAllDays && date.isNotEmpty) {
            _daily[date] = _shared.copy();
          }
        } else {
          _applyLegacyData(savedRows);
        }
      }
      _syncDailyValues();
      _revision++;
    });
  }

  void _applyLegacyData(List<dynamic> savedRows) {
    final otherEntries = <String>[];

    for (final row in savedRows.whereType<Map>()) {
      final fisMode = row['fisMode'] == true;
      if (fisMode) {
        _shared.tabellone = _readValue(row, ['quantita']).toUpperCase() == 'SI';
        _shared.segreteriaGiorni = _readValue(row, [
          'giornateSegreteria',
          'gionrateSegreteria',
          'numeroGiornateSegreteria',
          'numeroGionrateSegreteria',
          'NUMERO GIORNATE SEGRETERIA',
          'NUMERO GIONRATE SEGRETERIA',
          'NUMERO GIORNATE DI SEGRETERIA',
          'NUMERO GIONRATE DI SEGRETERIA',
        ]);
        _shared.segreteria = _shared.segreteriaGiorni.isNotEmpty;
        continue;
      }

      final dispositivo = _readValue(row, ['dispositivo']);
      if (dispositivo.isEmpty) continue;
      final quantita = _readValue(row, ['quantita']);
      final lower = dispositivo.toLowerCase();

      if (_legacyTabelloniDevices.contains(lower)) {
        _shared.tabellone = true;
        if (_shared.tabelloneNumero.isEmpty) {
          _shared.tabelloneNumero = quantita;
        }
      } else {
        otherEntries.add(
          quantita.isEmpty ? dispositivo : '$dispositivo ($quantita)',
        );
      }
    }

    _shared.altreApparecchiature = otherEntries.join(', ');
  }

  String _readValue(Map data, List<String> keys) {
    for (final key in keys) {
      final value = (data[key] ?? '').toString().trim();
      if (value.isNotEmpty) return value;
    }
    return '';
  }

  String _rowDate(Map row) =>
      _readValue(row, const ['date', 'data', 'giornata']);

  void _resetState() {
    _sameForAllDays = true;
    _shared = _EquipmentValues();
    _daily.clear();
  }

  void _syncDailyValues() {
    final activeDates = widget.dates.map(_isoDate).toSet();
    _daily.removeWhere((date, _) => !activeDates.contains(date));
    for (final date in activeDates) {
      _daily.putIfAbsent(date, () => _shared.copy());
    }
  }

  void _setSameForAllDays(bool value) {
    if (_sameForAllDays == value) return;
    setState(() {
      if (!value) {
        for (final date in widget.dates.map(_isoDate)) {
          _daily.putIfAbsent(date, () => _shared.copy());
        }
      } else if (_daily.isNotEmpty && _shared.isEmpty) {
        _shared = _daily.values.first.copy();
      }
      _sameForAllDays = value;
      _revision++;
    });
  }

  Widget _sectionHeader({
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.primary.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.primary.withValues(alpha: 0.22)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: cs.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: cs.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: cs.onSurface.withValues(alpha: 0.72),
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToggleRow({
    required String keyPrefix,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    required String fieldLabel,
    required String fieldValue,
    required ValueChanged<String> onFieldChanged,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colorScheme.outline.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    value ? 'SÌ' : 'NO',
                    style: TextStyle(
                      color: value
                          ? const Color(0xFF007AFF)
                          : colorScheme.onSurface.withValues(alpha: 0.65),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 8),
                  CupertinoSwitch(
                    value: value,
                    activeTrackColor: const Color(0xFF007AFF),
                    onChanged: (next) {
                      onChanged(next);
                      if (!next) onFieldChanged('');
                    },
                  ),
                ],
              ),
            ],
          ),
          if (value) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: 220,
              child: TextFormField(
                key: ValueKey('$keyPrefix-$title-$_revision'),
                initialValue: fieldValue,
                keyboardType: TextInputType.number,
                onChanged: onFieldChanged,
                decoration: InputDecoration(
                  labelText: fieldLabel,
                  hintText: 'Es. 1',
                  filled: true,
                  fillColor: colorScheme.surface.withValues(alpha: 0.95),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEquipmentFields(
    _EquipmentValues values, {
    required String keyPrefix,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        _buildToggleRow(
          keyPrefix: keyPrefix,
          title: 'Tabellone',
          subtitle: 'Indica se e quanti tabelloni sono stati utilizzati.',
          value: values.tabellone,
          onChanged: (value) => setState(() => values.tabellone = value),
          fieldLabel: 'Numero tabelloni',
          fieldValue: values.tabelloneNumero,
          onFieldChanged: (value) => values.tabelloneNumero = value,
        ),
        _buildToggleRow(
          keyPrefix: keyPrefix,
          title: 'Elaborazione Dati',
          subtitle: 'Indica se il servizio di elaborazione dati era previsto.',
          value: values.segreteria,
          onChanged: (value) => setState(() => values.segreteria = value),
          fieldLabel: 'Numero giorni',
          fieldValue: values.segreteriaGiorni,
          onFieldChanged: (value) => values.segreteriaGiorni = value,
        ),
        _buildToggleRow(
          keyPrefix: keyPrefix,
          title: 'Intermedi',
          subtitle: 'Indica se erano presenti punti intermedi.',
          value: values.intermedi,
          onChanged: (value) => setState(() => values.intermedi = value),
          fieldLabel: 'Numero intermedi',
          fieldValue: values.intermediNumero,
          onFieldChanged: (value) => values.intermediNumero = value,
        ),
        _buildToggleRow(
          keyPrefix: keyPrefix,
          title: 'Trasmissione dati',
          subtitle: 'Indica se sono stati usati sistemi di trasmissione dati.',
          value: values.trasmissioneDati,
          onChanged: (value) => setState(() => values.trasmissioneDati = value),
          fieldLabel: 'Quantità',
          fieldValue: values.trasmissioneDatiNumero,
          onFieldChanged: (value) => values.trasmissioneDatiNumero = value,
        ),
        _buildToggleRow(
          keyPrefix: keyPrefix,
          title: 'IDcam',
          subtitle: 'Indica se sono state utilizzate IDcam.',
          value: values.idCam,
          onChanged: (value) => setState(() => values.idCam = value),
          fieldLabel: 'Quantità',
          fieldValue: values.idCamNumero,
          onFieldChanged: (value) => values.idCamNumero = value,
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: colorScheme.outline.withValues(alpha: 0.3),
            ),
          ),
          child: TextFormField(
            key: ValueKey('$keyPrefix-altre-apparecchiature-$_revision'),
            initialValue: values.altreApparecchiature,
            maxLines: 3,
            onChanged: (value) => values.altreApparecchiature = value,
            decoration: InputDecoration(
              labelText: 'Altre apparecchiature',
              hintText: 'Indica eventuali altre apparecchiature utilizzate',
              filled: true,
              fillColor: colorScheme.surface.withValues(alpha: 0.95),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasMultipleDays = widget.dates.length > 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionHeader(
          title: 'Apparecchiatura',
          subtitle: 'Compila solo le voci effettivamente utilizzate.',
          icon: Icons.precision_manufacturing_rounded,
        ),
        if (hasMultipleDays) ...[
          const SizedBox(height: 12),
          Text(
            'Le apparecchiature sono state le stesse per tutte le giornate?',
            style: Theme.of(context)
                .textTheme
                .titleSmall
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            key: const ValueKey('same-equipment-all-days'),
            segments: const [
              ButtonSegment<bool>(value: true, label: Text('Sì')),
              ButtonSegment<bool>(value: false, label: Text('No')),
            ],
            selected: {_sameForAllDays},
            onSelectionChanged: (selection) {
              if (selection.isNotEmpty) {
                _setSameForAllDays(selection.first);
              }
            },
          ),
        ],
        const SizedBox(height: 12),
        if (!hasMultipleDays || _sameForAllDays)
          _buildEquipmentFields(_shared, keyPrefix: 'shared')
        else
          ...widget.dates.asMap().entries.map((entry) {
            final dateKey = _isoDate(entry.value);
            final values = _daily.putIfAbsent(
              dateKey,
              () => _shared.copy(),
            );
            return Card(
              key: ValueKey('equipment-day-$dateKey'),
              margin: const EdgeInsets.only(bottom: 12),
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                initiallyExpanded: entry.key == 0,
                leading: const Icon(Icons.event_outlined),
                title: Text(
                  formatItalianDate(entry.value),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                children: [
                  _buildEquipmentFields(values, keyPrefix: dateKey),
                ],
              ),
            );
          }),
      ],
    );
  }
}

class _EquipmentValues {
  _EquipmentValues({
    this.tabellone = false,
    this.tabelloneNumero = '',
    this.segreteria = false,
    this.segreteriaGiorni = '',
    this.intermedi = false,
    this.intermediNumero = '',
    this.trasmissioneDati = false,
    this.trasmissioneDatiNumero = '',
    this.idCam = false,
    this.idCamNumero = '',
    this.altreApparecchiature = '',
  });

  factory _EquipmentValues.fromGuided(Map data) => _EquipmentValues(
        tabellone: _isSi(data['tabellone']),
        tabelloneNumero: _value(data['tabelloneNumero']),
        segreteria: _isSi(data['segreteria']),
        segreteriaGiorni: _firstValue(
          data,
          const ['segreteriaGiorni', 'giornateSegreteria'],
        ),
        intermedi: _isSi(data['intermedi']),
        intermediNumero: _value(data['intermediNumero']),
        trasmissioneDati: _isSi(data['trasmissioneDati']),
        trasmissioneDatiNumero: _value(data['trasmissioneDatiNumero']),
        idCam: _isSi(data['IDcam']),
        idCamNumero: _value(data['IDcamNumero']),
        altreApparecchiature: _value(data['altreApparecchiature']),
      );

  bool tabellone;
  String tabelloneNumero;
  bool segreteria;
  String segreteriaGiorni;
  bool intermedi;
  String intermediNumero;
  bool trasmissioneDati;
  String trasmissioneDatiNumero;
  bool idCam;
  String idCamNumero;
  String altreApparecchiature;

  bool get isEmpty =>
      !tabellone &&
      !segreteria &&
      !intermedi &&
      !trasmissioneDati &&
      !idCam &&
      altreApparecchiature.trim().isEmpty;

  _EquipmentValues copy() => _EquipmentValues(
        tabellone: tabellone,
        tabelloneNumero: tabelloneNumero,
        segreteria: segreteria,
        segreteriaGiorni: segreteriaGiorni,
        intermedi: intermedi,
        intermediNumero: intermediNumero,
        trasmissioneDati: trasmissioneDati,
        trasmissioneDatiNumero: trasmissioneDatiNumero,
        idCam: idCam,
        idCamNumero: idCamNumero,
        altreApparecchiature: altreApparecchiature,
      );

  Map<String, dynamic> toMap({
    required bool sameForAllDays,
    String? date,
  }) =>
      {
        'guidedMode': true,
        'sameForAllDays': sameForAllDays,
        if (date != null) 'date': date,
        'tabellone': tabellone ? 'SI' : 'NO',
        'tabelloneNumero': tabellone ? tabelloneNumero.trim() : '',
        'segreteria': segreteria ? 'SI' : 'NO',
        'segreteriaGiorni': segreteria ? segreteriaGiorni.trim() : '',
        'intermedi': intermedi ? 'SI' : 'NO',
        'intermediNumero': intermedi ? intermediNumero.trim() : '',
        'trasmissioneDati': trasmissioneDati ? 'SI' : 'NO',
        'trasmissioneDatiNumero':
            trasmissioneDati ? trasmissioneDatiNumero.trim() : '',
        'IDcam': idCam ? 'SI' : 'NO',
        'IDcamNumero': idCam ? idCamNumero.trim() : '',
        'altreApparecchiature': altreApparecchiature.trim(),
      };
}

bool _isSi(Object? value) => _value(value).toUpperCase() == 'SI';

String _value(Object? value) => (value ?? '').toString().trim();

String _firstValue(Map data, List<String> keys) {
  for (final key in keys) {
    final value = _value(data[key]);
    if (value.isNotEmpty) return value;
  }
  return '';
}

String _isoDate(DateTime date) => '${date.year.toString().padLeft(4, '0')}-'
    '${date.month.toString().padLeft(2, '0')}-'
    '${date.day.toString().padLeft(2, '0')}';
