import assert from 'node:assert/strict';
import test from 'node:test';

import {
  calculateExpenseReport,
  isFederalHoliday,
  parseExpenseTariffs,
  summarizeExpenseEstimate,
} from '../api/expense-calculator.js';
import { DEFAULT_EXPENSE_TARIFFS } from '../api/expense-tariffs.js';

const config = {
  versions: [
    {
      id: 'test-2026',
      validFrom: '2026-04-01',
      kmRate: 0.40,
      holidayMultiplier: 1,
      ordinary: { baseHours: 4, baseAmount: 30, additionalHourly: 6 },
      specialist: { baseHours: 4, baseAmount: 40, additionalHourly: 10 },
      missedMeal: 15,
      dataProcessingDaily: 70,
      equipment: { standardScoreboard: 50, transmission: 5, idCam: 40 },
      sports: {
        nuoto: { dailyOrganization: 50 },
        'corsa su strada': { dailyOrganization: 50 },
        rally: {
          dailyOrganization: 100,
          dynamic: {
            rallySpecialStages: { label: 'Prove speciali (PS)', unit: 'PS', rate: 100 },
            rallyServiceParks: { label: 'Parchi assistenza', unit: 'parchi assistenza', rate: 40 },
            rallyRegroups: { label: 'Riordini', unit: 'riordini', rate: 40 },
            rallyStartFinish: { label: 'Start / arrivo', unit: 'start / arrivo', rate: 40 },
          },
          manualReview: false,
        },
      },
    },
  ],
};

function report({ sport = 'Corsa', date = '2026-06-02' } = {}) {
  return {
    gara: { nome: 'Gara test', sport, luogo: 'Sondrio' },
    cronometristi: [
      {
        nome: 'Mario Rossi',
        segreteria: 'NO',
        giorni: [{ data: date, ore: '5', km: '100', spese: '10' }],
      },
      {
        nome: 'Luigi Bianchi',
        segreteria: 'SI',
        giorni: [{ data: date, ore: '4', km: '', spese: '' }],
      },
    ],
    apparecchiature: [
      {
        guidedMode: true,
        tabellone: 'SI',
        tabelloneNumero: '1',
        intermedi: 'SI',
        intermediNumero: '2',
        trasmissioneDati: 'SI',
        trasmissioneDatiNumero: '2',
        IDcam: 'SI',
        IDcamNumero: '1',
      },
    ],
    pacchetto: { giornate: [date] },
  };
}

test('calculates personnel, travel, organization and equipment details', () => {
  const result = calculateExpenseReport(report(), config, {
    calculatedAt: new Date('2026-06-03T10:00:00Z'),
  });

  assert.equal(result.total, 276);
  assert.deepEqual(result.totalsByCategory, {
    personnel: 76,
    travel: 40,
    other: 10,
    organization: 50,
    equipment: 100,
  });
  assert.equal(result.requiresManualReview, true);
  assert.equal(result.tariffVersion, 'test-2026');
});

test('recognizes a federal holiday without applying an extra multiplier', () => {
  const holidayReport = report({ date: '2026-05-01' });
  holidayReport.cronometristi = [
    {
      nome: 'Mario Rossi',
      segreteria: 'NO',
      giorni: [{ data: '2026-05-01', ore: '4', km: '', spese: '' }],
    },
  ];
  holidayReport.apparecchiature = [];
  const result = calculateExpenseReport(holidayReport, config);

  assert.equal(isFederalHoliday('2026-05-01'), true);
  assert.equal(result.totalsByCategory.personnel, 30);
});

test('applies the specialist forfait and additional hourly rate', () => {
  const specialistReport = report();
  specialistReport.cronometristi = [
    {
      nome: 'Specialista test',
      segreteria: 'SI',
      giorni: [
        { data: '2026-06-02', ore: '4', km: '', spese: '' },
        { data: '2026-06-03', ore: '5', km: '', spese: '' },
      ],
    },
  ];
  specialistReport.pacchetto.giornate = ['2026-06-02', '2026-06-03'];
  specialistReport.apparecchiature = [];

  const result = calculateExpenseReport(specialistReport, config);
  const personnel = result.lines.filter((line) => line.category === 'personnel');

  assert.deepEqual(personnel.map((line) => line.amount), [40, 50]);
});

test('calculates Rally dynamic organization items', () => {
  const rallyReport = report({ sport: 'Rally' });
  rallyReport.sportParameters = {
    rallySpecialStages: 3,
    rallyServiceParks: 1,
    rallyRegroups: 2,
    rallyStartFinish: 1,
  };
  rallyReport.apparecchiature = [];
  const result = calculateExpenseReport(rallyReport, config);
  const dynamic = result.lines
    .filter((line) => line.subtype === 'sport-dynamic')
    .map((line) => line.amount);

  assert.deepEqual(dynamic, [300, 40, 80, 40]);
  assert.equal(result.requiresManualReview, false);
});

test('calculates every sport present in the Excel listino', () => {
  const sports = [
    ['Corsa in montagna', 50],
    ['Corsa su strada', 50],
    ['Sci Alpino FISI', 50],
    ['Sci Alpino FIS', 100],
    ['Triathlon', 50],
    ['Nuoto', 50],
    ['Hockey ghiaccio', 7],
    ['Ciclismo', 50],
    ['MTB', 50],
    ['Regolarita turistica', 60],
    ['Regolarita auto', 35],
    ['Sci Nordico / Biathlon FISI', 50],
    ['Sci Nordico / Biathlon FIS', 100],
    ['Canoa fluviale', 50],
  ];

  for (const [sport, dailyRate] of sports) {
    const sportReport = report({ sport });
    sportReport.cronometristi = [];
    sportReport.apparecchiature = [];
    const result = calculateExpenseReport(sportReport, DEFAULT_EXPENSE_TARIFFS);
    const organization = result.lines.find(
      (line) => line.category === 'organization' && line.subtype !== 'sport-dynamic',
    );

    assert.equal(organization?.amount, dailyRate, sport);
    assert.equal(
      result.warnings.some((warning) => warning.includes('non presente')),
      false,
      sport,
    );
  }
});

test('adds a manually entered organization amount for manual sports', () => {
  const manualReport = report({ sport: 'Corsa - FIDAL' });
  manualReport.cronometristi = [];
  manualReport.apparecchiature = [];
  manualReport.sportParameters = { manualOrganizationAmount: '275,50' };

  const result = calculateExpenseReport(manualReport, DEFAULT_EXPENSE_TARIFFS);
  const manualLine = result.lines.find((line) => line.subtype === 'sport-manual');

  assert.equal(manualLine?.amount, 275.5);
  assert.match(manualLine?.label ?? '', /Corsa - FIDAL/);
  assert.equal(result.requiresManualReview, true);
});

test('charges scoreboards, transmissions and IDcams for every race day', () => {
  const multiDayReport = report();
  multiDayReport.cronometristi = [];
  multiDayReport.pacchetto.giornate = ['2026-06-03', '2026-06-04'];

  const result = calculateExpenseReport(multiDayReport, config);
  const equipment = Object.fromEntries(
    result.lines
      .filter((line) => line.category === 'equipment')
      .map((line) => [line.label, line]),
  );

  assert.equal(equipment['Tabellone standard'].amount, 100);
  assert.equal(equipment['Dispositivi di trasmissione dati'].amount, 20);
  assert.equal(equipment.IDcam.amount, 80);
  assert.equal(equipment['Tabellone standard'].unit, 'unità × 2 giorni');
  assert.equal(result.totalsByCategory.organization, 100);
});

test('summarizes personnel and travel lines for estimates', () => {
  const sourceReport = report();
  const detailed = calculateExpenseReport(sourceReport, config);
  const summary = summarizeExpenseEstimate(detailed, sourceReport);

  const personnel = summary.lines.filter((line) => line.category === 'personnel');
  const travel = summary.lines.filter((line) => line.category === 'travel');

  assert.equal(personnel.length, 2);
  assert.equal(personnel[0].label, 'Indennità ordinaria per 1 crono');
  assert.equal(personnel[0].amount, 36);
  assert.equal(personnel[1].label, 'Indennità specialistica per 1 crono');
  assert.equal(personnel[1].amount, 40);
  assert.equal(travel.length, 1);
  assert.equal(travel[0].label, 'Rimborso chilometrico per 100 km');
  assert.equal(travel[0].amount, 40);
  assert.equal(summary.total, detailed.total);
});

test('requires tariff configuration from the environment', () => {
  assert.throws(() => parseExpenseTariffs(''), /Missing/);
  assert.deepEqual(parseExpenseTariffs(JSON.stringify(config)), config);
});

test('ships the agreed 2026 tariff in backend code', () => {
  const tariff = DEFAULT_EXPENSE_TARIFFS.versions[0];
  assert.equal(tariff.validFrom, '2026-04-01');
  assert.equal(tariff.kmRate, 0.40);
  assert.equal(tariff.sports.nuoto.dailyOrganization, 50);
  assert.equal(tariff.equipment.standardScoreboard, 50);
});
