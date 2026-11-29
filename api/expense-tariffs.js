// Tariffario applicativo usato dai preventivi amministrativi.
// Quando cambia una tariffa, mantenere le versioni precedenti per applicare
// sempre i valori validi alla data della gara.
export const DEFAULT_EXPENSE_TARIFFS = Object.freeze({
  versions: [
    {
      // Do not reuse this id after changing a rate: tariff versions are immutable.
      id: 'FICr-2026-04-01-r2',
      validFrom: '2026-04-01',
      kmRate: 0.40,
      // Values copied from the Listino sheet in Note_Spese_FICR.xlsx.
      holidayMultiplier: 1,
      ordinary: { baseHours: 4, baseAmount: 30, additionalHourly: 6 },
      specialist: { baseHours: 4, baseAmount: 40, additionalHourly: 10 },
      missedMeal: 15,
      dataProcessingDaily: 70,
      equipment: { standardScoreboard: 50, transmission: 5, idCam: 40 },
      sports: {
        'atletica - strada': { dailyOrganization: 50, intermediate: 20 },
        'atletica - pista': { dailyOrganization: 50 },
        'ciclismo': { dailyOrganization: 50, intermediate: 20 },
        corsa: { dailyOrganization: 50 },
        'corsa su strada': { dailyOrganization: 50 },
        'corsa - fidal': {
          manualReview: true,
          manualReviewMessage: 'Applicare la convenzione FIDAL vigente.',
        },
        'corsa in montagna': { dailyOrganization: 50 },
        hockey: { dailyOrganization: 7 },
        'hockey ghiaccio': { dailyOrganization: 7 },
        nuoto: { dailyOrganization: 50 },
        triathlon: { dailyOrganization: 50 },
        mtb: { dailyOrganization: 50 },
        'canoa fluviale': { dailyOrganization: 50 },
        'regolarita turistica': {
          dailyOrganization: 60,
          manualReview: false,
          manualReviewMessage:
            'Le postazioni della regolarità turistica richiedono verifica manuale.',
        },
        rally: {
          dailyOrganization: 100,
          dynamic: {
            rallySpecialStages: {
              label: 'Prove speciali (PS)',
              unit: 'PS',
              rate: 100,
            },
            rallyServiceParks: {
              label: 'Parchi assistenza',
              unit: 'parchi assistenza',
              rate: 40,
            },
            rallyRegroups: {
              label: 'Riordini',
              unit: 'riordini',
              rate: 40,
            },
            rallyStartFinish: {
              label: 'Start / arrivo',
              unit: 'start / arrivo',
              rate: 40,
            },
          },
          manualReview: false,
        },
        'regolarita auto': {
          dailyOrganization: 35,
          manualReview: false,
          manualReviewMessage:
            'Indicare e verificare manualmente il numero di postazioni di regolarità.',
        },
        'regolarita storiche': {
          manualReview: true,
          manualReviewMessage:
            'Indicare e verificare manualmente il numero di postazioni di regolarità.',
        },
        'sci alpinismo': {
          manualReview: true,
          manualReviewMessage:
            'Disciplina non presente nel tariffario automatico configurato.',
        },
        'sci alpino fis': { dailyOrganization: 100, intermediate: 20 },
        'sci alpino fisi': { dailyOrganization: 50, intermediate: 20 },
        'sci nordico / biathlon fisi': { dailyOrganization: 50 },
        'sci nordico / biathlon fis': { dailyOrganization: 100 },
        'sci nordico fisi': { dailyOrganization: 50 },
        'sci nordico fis': { dailyOrganization: 100 },
        'snowboard fisi': { dailyOrganization: 50 },
        'snowboard fis': { dailyOrganization: 100 },
        'altro (specificare)': {
          manualReview: true,
          manualReviewMessage: 'Sport da valorizzare manualmente.',
        },
      },
    },
  ],
});
