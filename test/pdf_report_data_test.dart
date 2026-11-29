import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:rapporto_servizio/pdf/generatore_pdf2.dart';

void main() {
  test('PDF schedule normalization preserves daily break data', () {
    final result = normalizzaOrariGiornataPdf({
      '2026-07-19': {
        'oraDa': '08:00',
        'oraA': '17:30',
        'pausa': 'true',
        'pausaOre': '1',
        'pausaMinuti': '30',
      },
    });

    expect(result['2026-07-19'], {
      'oraDa': '08:00',
      'oraA': '17:30',
      'pausa': 'true',
      'pausaOre': '1',
      'pausaMinuti': '30',
    });
  });

  test('PDF attachments are resized and compressed before upload', () {
    final source = img.Image(width: 2000, height: 1000);
    img.fill(source, color: img.ColorRgb8(30, 100, 180));

    final optimized = ottimizzaAllegatoPdf(
      Uint8List.fromList(img.encodePng(source)),
    );
    final decoded = img.decodeImage(optimized);

    expect(decoded, isNotNull);
    expect(decoded!.width, 1280);
    expect(decoded.height, 640);
  });

  test('PDF keeps equipment separated by day', () {
    final sections = normalizzaApparecchiaturePdf([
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

    expect(sections, hasLength(2));
    expect(sections[0]['date'], '2026-07-18');
    expect(sections[0]['tabelloneSi'], isTrue);
    expect(sections[0]['tabelloneNumero'], '2');
    expect(sections[1]['date'], '2026-07-19');
    expect(sections[1]['IDcamSi'], isTrue);
    expect(sections[1]['IDcamNumero'], '3');
  });

  test('PDF renders a report with daily equipment sections', () async {
    final bytes = await generaPdfBytesConDati({
      'gara': {
        'nome': 'Gara test',
        'dataDa': '2026-07-18',
        'dataA': '2026-07-19',
      },
      'cronometristi': <dynamic>[],
      'apparecchiature': [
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
      ],
      'danni': '',
      'allegati': <dynamic>[],
    });

    expect(bytes, isNotEmpty);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
  });
}
