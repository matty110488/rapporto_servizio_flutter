import 'app_environment.dart';

/// Central configuration for non-secret application parameters.
///
/// Secrets and environment-specific credentials must stay in Vercel, GitHub,
/// or Firebase configuration and must never be added to this file.
abstract final class AppConfig {
  /// Notion race databases, keyed by sporting season/year.
  ///
  /// Keep the entries ordered from oldest to newest. When a new annual
  /// database is ready, add it here after cloning the previous year's schema.
  static const Map<int, String> raceDatabaseIds = {
    2025: '2afde089ef9580e2b0e7d19d44f3a3f6',
    2026: '2b1de089ef9580729622ff9543046cbc',
    2027: '39bde089ef958021a47cd012c593d249',
  };

  static List<int> get configuredRaceYears =>
      List<int>.unmodifiable(raceDatabaseIds.keys);

  static List<String> get allRaceDatabaseIds =>
      List<String>.unmodifiable(raceDatabaseIds.values);

  /// The annual database used by operational screens on first load.
  ///
  /// If the calendar year has not been configured yet, keep the app usable by
  /// falling back to the most recent configured database.
  static int raceYearFor(DateTime date) =>
      raceDatabaseIds.containsKey(date.year) ? date.year : latestRaceYear;

  static int get currentRaceYear => raceYearFor(DateTime.now());

  static String get currentRaceDatabaseId => raceDatabaseIds[currentRaceYear]!;

  /// First database used by pages that load every configured year.
  static String get primaryRaceDatabaseId => raceDatabaseIds.values.first;

  /// Remaining databases loaded together with [primaryRaceDatabaseId].
  static List<String> get additionalRaceDatabaseIds =>
      List<String>.unmodifiable(raceDatabaseIds.values.skip(1));

  static int get latestRaceYear => raceDatabaseIds.keys.last;

  static const dashboardRefreshInterval = Duration(minutes: 5);
  static const raceDatabaseCacheDuration = Duration(minutes: 5);
  static const notificationBadgeRefreshInterval = Duration(seconds: 45);
  static const notificationsPageRefreshInterval = Duration(seconds: 30);
  static const reportDraftAutosaveInterval = Duration(seconds: 10);

  /// Vercel accepts request bodies up to 4.5 MB for this upload flow.
  static const int maxNotionPdfBytes = 4500000;

  /// Inventory databases use the same schema in test and production.
  static const String testInventoryDatabaseId =
      '403de089ef9580b38b92f90a77b42df5';
  static const String productionInventoryDatabaseId =
      '403de089ef9580298884dbbc72fab383';

  static String get inventoryDatabaseId => isTestEnvironment
      ? testInventoryDatabaseId
      : productionInventoryDatabaseId;

  /// Vercel request bodies are limited to roughly 4.5 MB.
  static const int maxInventoryAttachmentBytes = 4500000;
}

/// Notion property names used by the equipment inventory.
abstract final class NotionInventoryProperties {
  static const id = 'ID';
  static const type = 'Tipologia';
  static const brand = 'Marca';
  static const model = 'Modello';
  static const serialNumber = 'Numero seriale';
  static const ownership = 'Proprietà';
  static const purchaseDate = 'Data acquisto';
  static const lastMaintenanceDate = 'Data Ultima Manutenzione';
  static const retired = 'Radiato';
  static const notes = 'Note';
  static const documentation = 'Documentazione';
}

/// Notion property names that form the contract between the cloned annual
/// databases and the application.
abstract final class NotionRaceProperties {
  static const title = 'GARA';
  static const date = 'DATA GARA';
  static const location = "LOCALITA'";
  static const venue = 'SITO GARA';
  static const organizer = 'ORGANIZZATORE';
  static const packageId = 'ID SIC WIN';
  static const requestDate = 'DATA RICHIESTA';
  static const designatedTimekeepers = 'KRONOS DESIGNATI';
  static const serviceManager = 'DSC';
  static const secretaryPc = 'PC SEGRETERIA';
  static const equipment = 'APPARECCHIATURA';
  static const type = 'TIPOLOGIA';
  static const status = 'STATUS';
  static const files = 'Files & media';
}

/// Status values shared by filters, reports, archive, and Notion updates.
abstract final class RaceStatuses {
  static const toManage = 'DA GESTIRE';
  static const inProgress = 'IN PROGRESS';
  static const designationSent = 'DESIGNAZIONE INVIATA';
  static const coveredLabel = 'GARA COPERTA';
  static const completed = 'GARA COMPLETATA';
  static const sicWinOk = 'SICWIN OK';
  static const reportReceived = 'RAPPORTINO RICEVUTO';
  static const reportSentLabel = 'RAPPORTINO INVIATO';
  static const cancelled = 'ANNULLATA';

  static const reportCompilationAllowed = {
    designationSent,
    completed,
  };

  static const designationListAllowed = {
    designationSent,
    completed,
    sicWinOk,
  };

  static const archivedReports = {
    reportReceived,
    reportSentLabel,
  };
}
