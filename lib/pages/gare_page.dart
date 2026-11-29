import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../config/app_config.dart';
import '../constants/help_content.dart';
import '../models/gara.dart';
import '../models/gara_package.dart';
import '../models/race_weather.dart';
import '../services/notion_service.dart';
import '../services/prank_popup_service.dart';
import '../services/weather_service.dart';
import '../theme/app_theme.dart';
import '../utils/italian_date_formatter.dart';
import '../utils/notion_user.dart';
import '../widgets/app_ui.dart';
import '../widgets/help_dialog.dart';
import '../widgets/race_weather_view.dart';
import '../widgets/stopwatch_loading.dart';
import 'dettaglio_gara.dart';

class GarePage extends StatefulWidget {
  final Map<String, dynamic> loggedUser;
  final VoidCallback? onOpenHome;
  @visibleForTesting
  final List<Gara>? initialGare;

  const GarePage({
    super.key,
    required this.loggedUser,
    this.onOpenHome,
    this.initialGare,
  });

  @override
  State<GarePage> createState() => _GarePageState();
}

class _GarePageState extends State<GarePage> {
  late NotionService notion;
  List<Gara> gare = [];
  bool loading = true;
  Set<String> updatingGare = {};
  Set<String> expandedMonths = {};
  final Map<String, RaceWeather> weatherByRaceId = {};
  final WeatherService weatherService = WeatherService();
  int selectedYear = DateTime.now().year;
  _CalendarPeriod calendarPeriod = _CalendarPeriod.upcoming;
  _AssignmentFilter assignmentFilter = _AssignmentFilter.all;
  String sportFilter = '';

  @override
  void initState() {
    super.initState();

    if (!AppConfig.raceDatabaseIds.containsKey(selectedYear)) {
      selectedYear = AppConfig.latestRaceYear;
    }
    notion = NotionService(
      databaseId: AppConfig.raceDatabaseIds[selectedYear]!,
    );
    if (widget.initialGare == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        PrankPopupService.maybeShow(context, widget.loggedUser);
      });
    }

    if (widget.initialGare != null) {
      gare = List<Gara>.from(widget.initialGare!);
      expandedMonths = _defaultExpandedMonths(gare);
      loading = false;
    } else {
      load();
    }
  }

  Future<void> load({
    bool showSpinner = false,
    bool forceRefresh = false,
  }) async {
    if (showSpinner) {
      setState(() {
        loading = true;
      });
    }
    notion = NotionService(
      databaseId: AppConfig.raceDatabaseIds[selectedYear]!,
    );
    final results = await notion.fetchGare(forceRefresh: forceRefresh);
    final nextGare = results.map((e) => Gara.fromNotion(e)).toList();

    if (!mounted) return;
    setState(() {
      gare = nextGare;
      expandedMonths = _defaultExpandedMonths(nextGare);
      weatherByRaceId.clear();
      loading = false;
    });
    unawaited(
      _loadWeatherForRaces(nextGare, forceRefresh: forceRefresh),
    );
  }

  Future<void> _loadWeatherForRaces(
    List<Gara> source, {
    bool forceRefresh = false,
  }) async {
    final candidates = source.where(
      (gara) =>
          gara.status.trim().toUpperCase() != 'VENDUTA' &&
          RaceWeather.isForecastAvailableFor(gara.dataGara) &&
          (gara.localita.trim().isNotEmpty || gara.sitoGara.trim().isNotEmpty),
    );
    final results = await Future.wait(
      candidates.map(
        (gara) async => MapEntry(
          gara.id,
          await weatherService.fetchForRace(
            gara,
            forceRefresh: forceRefresh,
          ),
        ),
      ),
    );
    if (!mounted) return;
    setState(() {
      for (final result in results) {
        final weather = result.value;
        if (weather != null) weatherByRaceId[result.key] = weather;
      }
    });
  }

  Future<void> _changeYear(int year) async {
    if (year == selectedYear) return;
    setState(() {
      selectedYear = year;
      sportFilter = '';
      assignmentFilter = _AssignmentFilter.all;
      calendarPeriod = year < DateTime.now().year
          ? _CalendarPeriod.past
          : _CalendarPeriod.upcoming;
      loading = true;
    });
    await load();
  }

  String? get _loggedUserId {
    final id = widget.loggedUser['id'];
    if (id is String && id.isNotEmpty) return id;
    return null;
  }

  bool _isUserAssigned(Gara gara) {
    final userId = _loggedUserId;
    if (userId == null) return false;
    return gara.kronosIds.contains(userId);
  }

  bool _puoCandidarsi(Gara gara) {
    final upper = gara.status.trim().toUpperCase();
    return upper == RaceStatuses.toManage || upper == RaceStatuses.inProgress;
  }

  bool _isDisponibilitaData(Gara gara) {
    return _isUserAssigned(gara) && _puoCandidarsi(gara);
  }

  bool _isDesignato(Gara gara) {
    return _isUserAssigned(gara) && !_puoCandidarsi(gara);
  }

  bool _isPastEvent(Gara gara) {
    final end = _parseDate(gara.dataGaraFine);
    final start = _parseDate(gara.dataGara);
    final reference = end ?? start;
    if (reference == null) return false;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final eventDay = DateTime(reference.year, reference.month, reference.day);
    return eventDay.isBefore(today);
  }

  String _loggedUserName() {
    return extractNotionUserName(widget.loggedUser);
  }

  List<String> _parseDisponibilitaNames(String raw) {
    if (raw.trim().isEmpty) return [];
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }

  String _mergeDisponibilitaViaApp({
    required String currentValue,
    required String currentUserName,
    required bool join,
  }) {
    final names = _parseDisponibilitaNames(currentValue);
    bool containsName(String target) => names.any(
          (n) => n.toLowerCase() == target.toLowerCase(),
        );

    if (join) {
      if (!containsName(currentUserName)) {
        names.add(currentUserName);
      }
    } else {
      names.removeWhere(
        (n) => n.toLowerCase() == currentUserName.toLowerCase(),
      );
    }
    return names.join(', ');
  }

  List<Gara> _applyFilters(List<Gara> source) {
    var filtered = List<Gara>.from(source);
    filtered = filtered
        .where((g) => g.status.trim().toUpperCase() != 'VENDUTA')
        .toList();
    filtered = filtered.where((g) {
      final isPast = _isPastEvent(g);
      return calendarPeriod == _CalendarPeriod.past ? isPast : !isPast;
    }).toList();
    if (assignmentFilter == _AssignmentFilter.disponibilita) {
      filtered = filtered.where(_isDisponibilitaData).toList();
    } else if (assignmentFilter == _AssignmentFilter.designato) {
      filtered = filtered.where(_isDesignato).toList();
    }
    if (sportFilter.isNotEmpty) {
      filtered = filtered.where((g) => g.sport.trim() == sportFilter).toList();
    }
    return filtered;
  }

  Set<String> _defaultExpandedMonths(List<Gara> source) {
    final filtered = source
        .where((g) => g.status.trim().toUpperCase() != 'VENDUTA')
        .where((g) {
      final isPast = _isPastEvent(g);
      return calendarPeriod == _CalendarPeriod.past ? isPast : !isPast;
    }).toList();
    final grouped = _garePerMese(filtered);
    if (calendarPeriod == _CalendarPeriod.past) {
      return grouped.keys.take(2).toSet();
    }
    return grouped.keys.toSet();
  }

  List<String> _sportsOptions() {
    final sports = gare
        .where((g) => g.status.trim().toUpperCase() != 'VENDUTA')
        .map((g) => g.sport.trim())
        .where((s) => s.isNotEmpty)
        .toSet()
        .toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return sports;
  }

  Map<String, List<GaraPackage>> _garePerMese(List<Gara> source) {
    final sorted = List<Gara>.from(source)
      ..sort((a, b) {
        final da = _parseDate(a.dataGara);
        final db = _parseDate(b.dataGara);

        if (da != null && db != null) {
          final cmp = da.compareTo(db);
          if (cmp != 0) return cmp;
        } else if (da != null && db == null) {
          return -1;
        } else if (da == null && db != null) {
          return 1;
        }

        return a.titolo.toLowerCase().compareTo(b.titolo.toLowerCase());
      });

    final entries = _calendarEntries(sorted);
    final Map<String, List<GaraPackage>> grouped = {};
    for (final entry in entries) {
      final date = entry.startDate;
      final label = date == null ? 'Senza data' : _meseAnno(date);
      grouped.putIfAbsent(label, () => []).add(entry);
    }

    return grouped;
  }

  List<GaraPackage> _calendarEntries(List<Gara> sorted) =>
      buildGaraPackages(sorted);

  // Kept temporarily for compatibility with older calendar hot-reload states.
  // ignore: unused_element
  bool _canSuggestSamePackage(Gara previous, Gara candidate, Gara first) {
    final previousDate = _parseDate(previous.dataGara);
    final candidateDate = _parseDate(candidate.dataGara);
    if (previousDate == null || candidateDate == null) return false;

    final previousDay = DateTime(
      previousDate.year,
      previousDate.month,
      previousDate.day,
    );
    final candidateDay = DateTime(
      candidateDate.year,
      candidateDate.month,
      candidateDate.day,
    );
    final dayGap = candidateDay.difference(previousDay).inDays;
    if (dayGap < 1 || dayGap > 2) return false;

    final previousPlace = _normalizedPlace(previous);
    final candidatePlace = _normalizedPlace(candidate);
    if (previousPlace.isEmpty || previousPlace != candidatePlace) return false;

    final firstOrganizer = _normalizeText(first.organizzatore);
    final candidateOrganizer = _normalizeText(candidate.organizzatore);
    if (firstOrganizer.isNotEmpty &&
        candidateOrganizer.isNotEmpty &&
        firstOrganizer != candidateOrganizer) {
      return false;
    }

    final firstSport = _normalizeText(first.sport);
    final candidateSport = _normalizeText(candidate.sport);
    if (firstSport.isNotEmpty &&
        candidateSport.isNotEmpty &&
        firstSport != candidateSport) {
      return false;
    }

    return _titlesLookRelated(first.titolo, candidate.titolo);
  }

  bool _titlesLookRelated(String a, String b) {
    final aTokens = _titleTokens(a);
    final bTokens = _titleTokens(b);
    if (aTokens.isEmpty || bTokens.isEmpty) return false;

    final common = aTokens.intersection(bTokens);
    if (common.length >= 2) return true;

    final normalizedA = aTokens.join(' ');
    final normalizedB = bTokens.join(' ');
    return normalizedA.length >= 8 &&
        normalizedB.length >= 8 &&
        (normalizedA.contains(normalizedB) ||
            normalizedB.contains(normalizedA));
  }

  Set<String> _titleTokens(String value) {
    const ignored = {
      'gara',
      'giornata',
      'giornate',
      'sabato',
      'domenica',
      'venerdi',
      'venerdì',
      'lunedi',
      'lunedì',
      'martedi',
      'martedì',
      'mercoledi',
      'mercoledì',
      'giovedi',
      'giovedì',
      'prima',
      'seconda',
      'terza',
      '1',
      '2',
      '3',
    };
    return _normalizeText(value)
        .split(' ')
        .map((token) => token.trim())
        .where((token) => token.length > 2)
        .where((token) => !ignored.contains(token))
        .toSet();
  }

  String _normalizedPlace(Gara gara) {
    final localita = _normalizeText(gara.localita);
    if (localita.isNotEmpty) return localita;
    return _normalizeText(gara.sitoGara);
  }

  String _normalizeText(String value) {
    var text = value.toLowerCase().trim();
    const replacements = {
      'à': 'a',
      'è': 'e',
      'é': 'e',
      'ì': 'i',
      'ò': 'o',
      'ù': 'u',
    };
    replacements.forEach((from, to) {
      text = text.replaceAll(from, to);
    });
    text = text.replaceAll(RegExp(r'[^a-z0-9]+'), ' ');
    return text.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  // ignore: unused_element
  List<Gara> _sortGareByDate(List<Gara> source) {
    return List<Gara>.from(source)
      ..sort((a, b) {
        final da = _parseDate(a.dataGara);
        final db = _parseDate(b.dataGara);
        if (da != null && db != null) {
          final cmp = da.compareTo(db);
          if (cmp != 0) return cmp;
        }
        return a.titolo.toLowerCase().compareTo(b.titolo.toLowerCase());
      });
  }

  // ignore: unused_element
  int _compareCalendarEntries(_CalendarEntry a, _CalendarEntry b) {
    final da = a.startDate;
    final db = b.startDate;
    if (da != null && db != null) {
      final cmp = da.compareTo(db);
      if (cmp != 0) return cmp;
    } else if (da != null && db == null) {
      return -1;
    } else if (da == null && db != null) {
      return 1;
    }
    return a.title.toLowerCase().compareTo(b.title.toLowerCase());
  }

  Future<void> _toggleDisponibilita(Gara gara, bool join) async {
    setState(() {
      updatingGare.add(gara.id);
    });

    try {
      final result = await _updateDisponibilita(gara, join);
      await load();
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _availabilitySnackText(
              garaTitle: gara.titolo,
              joined: join,
              notificationResult: result.notificationResult,
              notificationError: result.notificationError,
            ),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Errore durante l\'aggiornamento: $e')),
      );
    } finally {
      if (mounted) {
        setState(() {
          updatingGare.remove(gara.id);
        });
      }
    }
  }

  Future<_AvailabilityUpdateResult> _updateDisponibilita(
    Gara gara,
    bool join,
  ) async {
    final userId = _loggedUserId;
    if (userId == null) throw StateError('Utente non riconosciuto.');

    List<String> ids;
    try {
      ids = await notion.fetchKronosDesignatiIds(gara.id);
    } catch (_) {
      ids = List<String>.from(gara.kronosIds);
    }
    if (join) {
      if (!ids.contains(userId)) ids.add(userId);
    } else {
      ids.removeWhere((id) => id == userId);
    }

    String currentDisponibilitaViaApp = '';
    try {
      currentDisponibilitaViaApp =
          await notion.fetchDisponibilitaViaAppText(gara.id);
    } catch (_) {
      currentDisponibilitaViaApp = '';
    }
    final disponibilitaViaApp = _mergeDisponibilitaViaApp(
      currentValue: currentDisponibilitaViaApp,
      currentUserName: _loggedUserName(),
      join: join,
    );
    await notion.updateKronosDesignati(
      gara.id,
      ids,
      disponibilitaViaApp: disponibilitaViaApp,
    );

    AdminNotificationResult? notificationResult;
    String? notificationError;
    try {
      notificationResult = await notion.notifyAdminsAvailability(
        garaId: gara.id,
        garaTitolo: gara.titolo,
        userId: userId,
        userName: _loggedUserName(),
        available: join,
      );
    } catch (e) {
      notificationError = e.toString();
      debugPrint('Notifica admin fallita: $e');
    }
    return _AvailabilityUpdateResult(
      notificationResult: notificationResult,
      notificationError: notificationError,
    );
  }

  Future<void> _togglePackageDisponibilita(GaraPackage entry) async {
    final candidabili = entry.gare.where(_puoCandidarsi).toList();
    if (_loggedUserId == null || candidabili.isEmpty) return;

    final join = !candidabili.every(_isUserAssigned);
    final targets =
        candidabili.where((gara) => _isUserAssigned(gara) != join).toList();
    if (targets.isEmpty) return;

    setState(() {
      updatingGare.addAll(candidabili.map((gara) => gara.id));
    });

    var completed = 0;
    try {
      for (final gara in targets) {
        await _updateDisponibilita(gara, join);
        completed++;
      }
      await load();
      if (!mounted) return;
      final action = join
          ? 'Disponibilità data per tutto il pacchetto'
          : 'Disponibilità rimossa da tutto il pacchetto';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$action (${targets.length} giornate).')),
      );
    } catch (e) {
      await load();
      if (!mounted) return;
      final partial = completed == 0
          ? ''
          : ' Aggiornate $completed giornate su ${targets.length}.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Errore durante l\'aggiornamento del pacchetto.$partial $e',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          updatingGare.removeAll(candidabili.map((gara) => gara.id));
        });
      }
    }
  }

  String _availabilitySnackText({
    required String garaTitle,
    required bool joined,
    required AdminNotificationResult? notificationResult,
    required String? notificationError,
  }) {
    final action = joined
        ? 'Ti sei reso disponibile per $garaTitle'
        : 'Hai annullato la disponibilita per $garaTitle';

    if (notificationResult != null) {
      if (notificationResult.sent > 0) {
        return '$action. Notifiche inviate agli admin: ${notificationResult.sent}.';
      }
      if (notificationResult.reason.isNotEmpty) {
        return '$action. Nessun admin notificato: ${notificationResult.reason}.';
      }
      if (notificationResult.errors.isNotEmpty) {
        return '$action. Notifica admin non consegnata: ${notificationResult.errors.first}.';
      }
      return '$action. Nessun admin notificato.';
    }

    if (notificationError != null && notificationError.isNotEmpty) {
      return '$action. Notifica admin fallita: $notificationError';
    }

    return action;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _applyFilters(gare);
    final grouped = _garePerMese(filtered);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: AppSpacing.md,
        title: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onLongPress: () => PrankPopupService.showCheckeredFlag(context),
          child: const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('Calendario gare'),
          ),
        ),
        actions: _buildAppBarActions(),
      ),
      body: ValtellinaBackground(
        crispMountains: true,
        child: SafeArea(
          top: false,
          child: loading
              ? _buildLoadingState()
              : RefreshIndicator(
                  onRefresh: () => load(forceRefresh: true),
                  child: grouped.isEmpty
                      ? _buildEmptyState(filtersEnabled: true)
                      : ListView(
                          padding: const EdgeInsets.fromLTRB(
                            AppSpacing.sm,
                            AppSpacing.sm,
                            AppSpacing.sm,
                            AppSpacing.lg,
                          ),
                          children: [
                            _buildFilters(filtered.length),
                            ...grouped.entries.map(_buildMonthSection),
                          ],
                        ),
                ),
        ),
      ),
    );
  }

  List<Widget> _buildAppBarActions() {
    return [
      PopupMenuButton<_CalendarMenuAction>(
        tooltip: 'Altre azioni',
        icon: const Icon(Icons.more_horiz_rounded),
        onSelected: (action) {
          switch (action) {
            case _CalendarMenuAction.refresh:
              load(showSpinner: true, forceRefresh: true);
            case _CalendarMenuAction.help:
              showHelpDialog(
                context,
                'Calendario',
                HelpContent.calendario,
              );
            case _CalendarMenuAction.home:
              if (widget.onOpenHome != null) {
                widget.onOpenHome!();
              } else {
                Navigator.of(context).popUntil((route) => route.isFirst);
              }
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: _CalendarMenuAction.refresh,
            enabled: !loading,
            child: const ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.refresh_rounded),
              title: Text('Aggiorna'),
            ),
          ),
          const PopupMenuItem(
            value: _CalendarMenuAction.help,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.help_outline_rounded),
              title: Text('Aiuto'),
            ),
          ),
          const PopupMenuItem(
            value: _CalendarMenuAction.home,
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.home_outlined),
              title: Text('Home'),
            ),
          ),
        ],
      ),
    ];
  }

  Widget _buildLoadingState() {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 20),
      children: [
        const AppSurface(
          child: SizedBox(
            height: 98,
            child: Center(
              child: StopwatchLoading(label: 'Caricamento calendario gare...'),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEmptyState({bool filtersEnabled = false}) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(20),
      children: [
        if (filtersEnabled) ...[
          _buildFilters(0),
        ],
        AppEmptyState(
          icon: Icons.event_busy_outlined,
          title: 'Nessuna gara disponibile',
          message:
              'Prova a cambiare periodo o filtri, oppure aggiorna il calendario.',
          action: FilledButton.icon(
            onPressed: () => load(showSpinner: true, forceRefresh: true),
            icon: const Icon(Icons.refresh),
            label: const Text('Aggiorna'),
          ),
        ),
      ],
    );
  }

  Widget _buildFilters(int visibleCount) {
    final sports = _sportsOptions();
    final periodLabel =
        calendarPeriod == _CalendarPeriod.upcoming ? 'prossime' : 'passate';
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildGeneralFilters(sports),
          const SizedBox(height: AppSpacing.xs),
          _buildAssignmentFilters(),
          const SizedBox(height: AppSpacing.sm),
          Text(
            '$visibleCount ${visibleCount == 1 ? 'gara' : 'gare'} $periodLabel',
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          _buildStatusLegend(),
        ],
      ),
    );
  }

  Widget _buildStatusLegend() {
    const entries = [
      (
        RaceStatuses.toManage,
        'Équipe cronometristi ancora da definire. Puoi dare la tua disponibilità.',
      ),
      (
        RaceStatuses.inProgress,
        'Équipe cronometristi in corso di definizione. Puoi dare la tua disponibilità.',
      ),
      (
        RaceStatuses.coveredLabel,
        'Équipe cronometristi definita. Non puoi dare la tua disponibilità.',
      ),
      (RaceStatuses.completed, 'Gara conclusa.'),
      (RaceStatuses.cancelled, 'Gara annullata.'),
    ];

    return AppSurface(
      key: const ValueKey('race-status-legend'),
      padding: EdgeInsets.zero,
      child: Material(
        type: MaterialType.transparency,
        borderRadius: BorderRadius.circular(AppRadii.large),
        clipBehavior: Clip.antiAlias,
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          childrenPadding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            0,
            AppSpacing.md,
            AppSpacing.md,
          ),
          leading: const Icon(Icons.info_outline_rounded),
          title: const Text(
            'Legenda stati gara',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          children: [
            for (var index = 0; index < entries.length; index++) ...[
              if (index > 0) const Divider(height: AppSpacing.md),
              _statusLegendRow(entries[index].$1, entries[index].$2),
            ],
          ],
        ),
      ),
    );
  }

  Widget _statusLegendRow(String status, String description) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(width: 132, child: _statusChip(status)),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Text(
            description,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGeneralFilters(List<String> sports) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stackPeriod = constraints.maxWidth < 340;
        final yearAndSport = Row(
          children: [
            _buildYearFilter(),
            const SizedBox(width: 6),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: _buildSportFilter(sports),
                ),
              ),
            ),
          ],
        );

        if (stackPeriod) {
          return Column(
            key: const ValueKey('calendar-general-filters-stacked'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              yearAndSport,
              const SizedBox(height: AppSpacing.xxs),
              _buildPeriodFilter(),
            ],
          );
        }

        final periodWidth = (constraints.maxWidth * 0.43).clamp(150.0, 174.0);
        return Row(
          key: const ValueKey('calendar-general-filters-inline'),
          children: [
            _buildYearFilter(),
            const SizedBox(width: 6),
            Expanded(
              child: Align(
                alignment: Alignment.centerLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 160),
                  child: _buildSportFilter(sports),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(width: periodWidth, child: _buildPeriodFilter()),
          ],
        );
      },
    );
  }

  Widget _buildSportFilter(List<String> sports) {
    return Container(
      key: const ValueKey('calendar-sport-filter'),
      height: 40,
      padding: const EdgeInsets.only(left: 10, right: 6),
      decoration: BoxDecoration(
        color: sportFilter.isEmpty ? AppColors.surface : AppColors.primarySoft,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color:
              sportFilter.isEmpty ? AppColors.border : const Color(0xFFB9D7F3),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: sportFilter,
          isDense: true,
          isExpanded: true,
          borderRadius: BorderRadius.circular(AppRadii.medium),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          style: const TextStyle(
            color: AppColors.textPrimary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          selectedItemBuilder: (context) => [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text('Sport'),
            ),
            ...sports.map(
              (sport) => Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  sport,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
          items: [
            const DropdownMenuItem<String>(
              value: '',
              child: Text('Tutti gli sport'),
            ),
            ...sports.map(
              (sport) => DropdownMenuItem<String>(
                value: sport,
                child: Text(sport),
              ),
            ),
          ],
          onChanged: (value) => setState(() => sportFilter = value ?? ''),
        ),
      ),
    );
  }

  Widget _buildAssignmentFilters() {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth < 340 ? 4.0 : 8.0;
        return SegmentedButton<_AssignmentFilter>(
          key: const ValueKey('calendar-assignment-filters'),
          showSelectedIcon: false,
          expandedInsets: EdgeInsets.zero,
          style: ButtonStyle(
            alignment: Alignment.center,
            tapTargetSize: MaterialTapTargetSize.padded,
            visualDensity: VisualDensity.compact,
            minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
            padding: WidgetStatePropertyAll(
              EdgeInsets.symmetric(horizontal: horizontalPadding),
            ),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            foregroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? Colors.white
                  : AppColors.textPrimary,
            ),
            backgroundColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.selected)
                  ? AppColors.primary
                  : AppColors.surface,
            ),
            side: WidgetStateProperty.resolveWith(
              (states) => BorderSide(
                color: states.contains(WidgetState.selected)
                    ? AppColors.primary
                    : AppColors.border,
              ),
            ),
            shape: WidgetStatePropertyAll(
              RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadii.small),
              ),
            ),
          ),
          segments: const [
            ButtonSegment<_AssignmentFilter>(
              value: _AssignmentFilter.all,
              label: Text('Tutte'),
            ),
            ButtonSegment<_AssignmentFilter>(
              value: _AssignmentFilter.disponibilita,
              label: Text('Disponibile'),
            ),
            ButtonSegment<_AssignmentFilter>(
              value: _AssignmentFilter.designato,
              label: Text('Designato'),
            ),
          ],
          selected: {assignmentFilter},
          onSelectionChanged: (selection) {
            setState(() => assignmentFilter = selection.first);
          },
        );
      },
    );
  }

  Widget _buildYearFilter() {
    return DropdownButtonHideUnderline(
      child: DropdownButton<int>(
        value: selectedYear,
        borderRadius: BorderRadius.circular(AppRadii.medium),
        icon: const Icon(Icons.keyboard_arrow_down_rounded),
        style: const TextStyle(
          color: AppColors.textPrimary,
          fontSize: 17,
          fontWeight: FontWeight.w700,
        ),
        items: AppConfig.configuredRaceYears
            .toList()
            .reversed
            .map(
              (year) => DropdownMenuItem<int>(
                value: year,
                child: Text('$year'),
              ),
            )
            .toList(),
        onChanged: (year) {
          if (year != null) _changeYear(year);
        },
      ),
    );
  }

  Widget _buildPeriodFilter() {
    return SegmentedButton<_CalendarPeriod>(
      showSelectedIcon: false,
      style: ButtonStyle(
        alignment: Alignment.center,
        tapTargetSize: MaterialTapTargetSize.padded,
        minimumSize: const WidgetStatePropertyAll(Size(0, 40)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 10),
        ),
        textStyle: const WidgetStatePropertyAll(
          TextStyle(fontWeight: FontWeight.w600, fontSize: 12),
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.primaryDeep
              : AppColors.textSecondary,
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? AppColors.surface
              : const Color(0xFFEFF2F6),
        ),
        side: const WidgetStatePropertyAll(BorderSide.none),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.small),
          ),
        ),
      ),
      segments: const [
        ButtonSegment<_CalendarPeriod>(
          value: _CalendarPeriod.upcoming,
          label: Text('Prossime', textAlign: TextAlign.center),
        ),
        ButtonSegment<_CalendarPeriod>(
          value: _CalendarPeriod.past,
          label: Text('Passate', textAlign: TextAlign.center),
        ),
      ],
      selected: {calendarPeriod},
      onSelectionChanged: (selection) {
        setState(() {
          calendarPeriod = selection.first;
          expandedMonths = _defaultExpandedMonths(gare);
        });
      },
    );
  }

  Widget _buildMonthSection(MapEntry<String, List<GaraPackage>> entry) {
    final isExpanded = expandedMonths.contains(entry.key);
    final raceCount = entry.value.fold<int>(
      0,
      (count, calendarEntry) => count + calendarEntry.gare.length,
    );
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: PageStorageKey(entry.key),
          initiallyExpanded: isExpanded,
          minTileHeight: 44,
          dense: true,
          visualDensity: VisualDensity.compact,
          tilePadding: EdgeInsets.zero,
          childrenPadding: const EdgeInsets.only(top: AppSpacing.xs),
          title: Row(
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: AppSpacing.xs),
              Expanded(
                child: Text(
                  entry.key.toUpperCase(),
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.35,
                  ),
                ),
              ),
              Text(
                '$raceCount ${raceCount == 1 ? 'gara' : 'gare'}',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),
          onExpansionChanged: (open) {
            setState(() {
              if (open) {
                expandedMonths.add(entry.key);
              } else {
                expandedMonths.remove(entry.key);
              }
            });
          },
          children: entry.value
              .map((calendarEntry) => Padding(
                    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
                    child: _buildCalendarEntryCard(calendarEntry),
                  ))
              .toList(),
        ),
      ),
    );
  }

  Widget _buildCalendarEntryCard(GaraPackage entry) {
    if (entry.isPackage) return _buildPackageCard(entry);
    return _buildRaceCard(entry.gare.first);
  }

  Widget _buildPackageCard(GaraPackage entry) {
    final gare = entry.gare;
    final main = gare.first;
    final candidabili = gare.where(_puoCandidarsi).toList();
    final packageUpdating =
        candidabili.any((gara) => updatingGare.contains(gara.id));
    final allPackageAssigned =
        candidabili.isNotEmpty && candidabili.every(_isUserAssigned);
    final packageLabel = entry.suggested ? 'Gara in più giorni' : 'Pacchetto';
    final packageColor =
        entry.suggested ? const Color(0xFF9D6400) : const Color(0xFF1F5FA8);
    final packageSoft =
        entry.suggested ? const Color(0xFFFFF3DE) : const Color(0xFFE4F0FF);

    return AppCard(
      variant: AppCardVariant.outlined,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                label: _formatEntryDateRange(entry),
                child: Container(
                  width: 52,
                  constraints: const BoxConstraints(minHeight: 66),
                  padding: const EdgeInsets.symmetric(vertical: 7),
                  decoration: BoxDecoration(
                    color: AppColors.primarySoft,
                    borderRadius: BorderRadius.circular(AppRadii.small),
                  ),
                  child: ExcludeSemantics(child: _dateBadge(main)),
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      entry.title,
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 6),
                    AppStatusBadge(
                      label: packageLabel,
                      foregroundColor: packageColor,
                      backgroundColor: packageSoft,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: 5,
                      children: [
                        _metaLine(
                          Icons.date_range_outlined,
                          _formatEntryDateRange(entry),
                        ),
                        _metaLine(
                          Icons.view_day_outlined,
                          '${gare.length} giornate',
                        ),
                        if (main.sport.isNotEmpty)
                          _metaLine(Icons.sports_outlined, main.sport),
                        if (main.localita.isNotEmpty)
                          _metaLine(Icons.place_outlined, main.localita),
                        if (!entry.suggested &&
                            (entry.packageId ?? '').isNotEmpty)
                          _metaLine(Icons.tag_rounded, entry.packageId!),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          const Divider(height: 1),
          Column(
            children: [
              for (var index = 0; index < gare.length; index++) ...[
                _buildPackageDayRow(gare[index]),
                if (index < gare.length - 1) const Divider(height: 1),
              ],
            ],
          ),
          if (_loggedUserId != null && candidabili.isNotEmpty) ...[
            const Divider(height: AppSpacing.md),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                style: _availabilityActionStyle(
                  requestingAvailability: !allPackageAssigned,
                ),
                onPressed: packageUpdating
                    ? null
                    : () => _togglePackageDisponibilita(entry),
                icon: packageUpdating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        allPackageAssigned
                            ? Icons.person_remove_alt_1
                            : Icons.group_add_outlined,
                      ),
                label: Text(
                  allPackageAssigned
                      ? 'Rimuovimi da tutte le gare'
                      : 'Mi rendo disponibile per tutte le gare',
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPackageDayRow(Gara gara) {
    final candidabile = _puoCandidarsi(gara);
    final assigned = _isUserAssigned(gara);
    final designato = _isDesignato(gara);
    final updating = updatingGare.contains(gara.id);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        overlayColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.pressed)
              ? AppColors.cardPressed
              : null,
        ),
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => DettaglioGara(
                gara: gara,
                loggedUser: widget.loggedUser,
              ),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _fmtDateWithWeekday(gara.dataGara) ?? '-',
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right,
                    color: AppColors.textSecondary,
                    size: 20,
                  ),
                ],
              ),
              Text(
                gara.titolo,
                softWrap: true,
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 6),
              _statusChip(gara.status),
              if (assigned || designato) ...[
                const SizedBox(height: AppSpacing.xs),
                _involvementChip(
                  designato ? 'Sei designato' : 'Disponibilità data',
                  designato
                      ? Icons.verified_user_outlined
                      : Icons.person_pin_circle_outlined,
                ),
              ],
              if (weatherByRaceId[gara.id] != null) ...[
                const SizedBox(height: AppSpacing.xs),
                RaceWeatherPill(
                  weather: weatherByRaceId[gara.id]!,
                ),
              ],
              if (_loggedUserId != null && candidabile) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: _availabilityActionStyle(
                      requestingAvailability: !assigned,
                    ),
                    onPressed: updating
                        ? null
                        : () => _toggleDisponibilita(gara, !assigned),
                    icon: updating
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(
                            assigned
                                ? Icons.person_remove_alt_1
                                : Icons.person_add_alt_1,
                          ),
                    label: Text(
                      assigned
                          ? 'Rimuovimi da questa giornata'
                          : 'Mi rendo disponibile per questa giornata',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRaceCard(Gara g) {
    final showAction = _loggedUserId != null;
    final candidabile = _puoCandidarsi(g);
    final assigned = _isUserAssigned(g);
    final designato = _isDesignato(g);
    final hasDateRange = g.dataGaraFine.isNotEmpty &&
        _parseDate(g.dataGaraFine) != _parseDate(g.dataGara);

    return AppCard(
      variant: AppCardVariant.outlined,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => DettaglioGara(
              gara: g,
              loggedUser: widget.loggedUser,
            ),
          ),
        );
      },
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            label: _formatDateRange(g),
            child: Container(
              width: 52,
              constraints: const BoxConstraints(minHeight: 66),
              padding: const EdgeInsets.symmetric(vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.primarySoft,
                borderRadius: BorderRadius.circular(AppRadii.small),
              ),
              child: ExcludeSemantics(child: _dateBadge(g)),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  g.titolo,
                  softWrap: true,
                  style: const TextStyle(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    height: 1.2,
                  ),
                ),
                const SizedBox(height: 6),
                _statusChip(g.status),
                if (hasDateRange ||
                    g.sport.isNotEmpty ||
                    g.localita.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: AppSpacing.sm,
                    runSpacing: 5,
                    children: [
                      if (hasDateRange)
                        _metaLine(
                          Icons.date_range_outlined,
                          _formatDateRange(g),
                        ),
                      if (g.sport.isNotEmpty)
                        _metaLine(Icons.sports_outlined, g.sport),
                      if (g.localita.isNotEmpty)
                        _metaLine(Icons.place_outlined, g.localita),
                    ],
                  ),
                ],
                if (weatherByRaceId[g.id] != null) ...[
                  const SizedBox(height: AppSpacing.xs),
                  RaceWeatherPill(weather: weatherByRaceId[g.id]!),
                ],
                if (assigned || designato) ...[
                  const SizedBox(height: AppSpacing.xs),
                  _involvementChip(
                    designato ? 'Sei designato' : 'Disponibilità data',
                    designato
                        ? Icons.verified_user_outlined
                        : Icons.person_pin_circle_outlined,
                  ),
                ],
                if (showAction && candidabile) ...[
                  const SizedBox(height: AppSpacing.xs),
                  OutlinedButton.icon(
                    style: _availabilityActionStyle(
                      requestingAvailability: !assigned,
                    ),
                    onPressed: updatingGare.contains(g.id)
                        ? null
                        : () => _toggleDisponibilita(g, !assigned),
                    icon: updatingGare.contains(g.id)
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(assigned
                            ? Icons.person_remove_alt_1
                            : Icons.person_add_alt_1),
                    label: Text(assigned
                        ? 'Rimuovimi dalla gara'
                        : 'Mi rendo disponibile'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  ButtonStyle? _availabilityActionStyle({
    required bool requestingAvailability,
  }) {
    if (!requestingAvailability) return null;

    return ButtonStyle(
      foregroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return Colors.white;
      }),
      backgroundColor: WidgetStateProperty.resolveWith<Color?>((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return AppColors.primary;
      }),
      side: WidgetStateProperty.resolveWith<BorderSide?>((states) {
        if (states.contains(WidgetState.disabled)) return null;
        return const BorderSide(color: AppColors.primary);
      }),
    );
  }

  Widget _dateBadge(Gara gara) {
    final date = _parseDate(gara.dataGara);
    if (date == null) {
      return const Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.event_busy, color: Color(0xFF6D7E91)),
          SizedBox(height: 4),
          Text(
            'N/D',
            style: TextStyle(
              color: Color(0xFF27415F),
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      );
    }
    final day = DateFormat('dd').format(date);
    final weekday = italianShortWeekday(date);
    const shortMonths = [
      'GEN',
      'FEB',
      'MAR',
      'APR',
      'MAG',
      'GIU',
      'LUG',
      'AGO',
      'SET',
      'OTT',
      'NOV',
      'DIC',
    ];
    final month = shortMonths[date.month - 1];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          weekday,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          day,
          style: const TextStyle(
            color: AppColors.primary,
            fontSize: 22,
            fontWeight: FontWeight.w800,
            height: 1,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          month,
          style: const TextStyle(
            color: AppColors.textSecondary,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
          ),
        ),
      ],
    );
  }

  Widget _metaLine(IconData icon, String text) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  Widget _involvementChip(String label, IconData icon) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFE8F7EF),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: const Color(0xFF1D7C4B)),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Color(0xFF1D7C4B),
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  String _meseAnno(DateTime date) {
    const mesi = [
      'Gennaio',
      'Febbraio',
      'Marzo',
      'Aprile',
      'Maggio',
      'Giugno',
      'Luglio',
      'Agosto',
      'Settembre',
      'Ottobre',
      'Novembre',
      'Dicembre',
    ];
    final nome = mesi[date.month - 1];
    return '$nome ${date.year}';
  }

  DateTime? _parseDate(String value) => DateTime.tryParse(value);

  String _formatDateRange(Gara gara) {
    final start = _fmtDateWithWeekday(gara.dataGara);
    final end = gara.dataGaraFine.isNotEmpty
        ? _fmtDateWithWeekday(gara.dataGaraFine)
        : start;
    if (start == null && end == null) return '-';
    if (start != null && end != null && start != end) return '$start - $end';
    return start ?? end ?? '-';
  }

  String _formatEntryDateRange(GaraPackage entry) {
    final start = entry.startDate;
    final end = entry.endDate ?? start;
    if (start == null && end == null) return '-';
    final formattedStart = start == null ? null : formatItalianDate(start);
    final formattedEnd = end == null ? null : formatItalianDate(end);
    if (formattedStart != null &&
        formattedEnd != null &&
        formattedStart != formattedEnd) {
      return '$formattedStart - $formattedEnd';
    }
    return formattedStart ?? formattedEnd ?? '-';
  }

  String? _fmtDateWithWeekday(String iso) {
    return formatItalianIsoDate(iso);
  }

  _StatusStyle _statusStyle(String status) {
    final upper = status.trim().toUpperCase();
    if (upper == RaceStatuses.designationSent ||
        upper == RaceStatuses.coveredLabel) {
      return const _StatusStyle(
        soft: Color(0xFFE4F0FF),
        strong: Color(0xFF1F5FA8),
        accent: Color(0xFF2D83D6),
      );
    }
    if (upper == RaceStatuses.completed ||
        upper == RaceStatuses.sicWinOk ||
        upper == RaceStatuses.reportReceived ||
        upper == RaceStatuses.reportSentLabel) {
      return const _StatusStyle(
        soft: Color(0xFFE8F7EF),
        strong: Color(0xFF1D7C4B),
        accent: Color(0xFF2EA568),
      );
    }
    if (upper == RaceStatuses.inProgress) {
      return const _StatusStyle(
        soft: Color(0xFFFFF3DE),
        strong: Color(0xFF9D6400),
        accent: Color(0xFFE2A53C),
      );
    }
    if (upper == RaceStatuses.cancelled) {
      return const _StatusStyle(
        soft: Color(0xFFFFE9E7),
        strong: Color(0xFF9E2A22),
        accent: Color(0xFFD64B42),
      );
    }
    if (upper == RaceStatuses.toManage) {
      return const _StatusStyle(
        soft: Color(0xFFEDEBFF),
        strong: Color(0xFF5146A8),
        accent: Color(0xFF7568D8),
      );
    }
    return const _StatusStyle(
      soft: Color(0xFFEDEFF3),
      strong: Color(0xFF515A68),
      accent: Color(0xFF8B95A5),
    );
  }

  Widget _statusChip(String status) {
    final style = _statusStyle(status);
    final text = status.trim().isEmpty ? 'N/D' : Gara.statusLabel(status);
    return AppStatusBadge(
      label: text,
      foregroundColor: style.strong,
      backgroundColor: style.soft,
    );
  }
}

class _StatusStyle {
  final Color soft;
  final Color strong;
  final Color accent;

  const _StatusStyle({
    required this.soft,
    required this.strong,
    required this.accent,
  });
}

class _AvailabilityUpdateResult {
  const _AvailabilityUpdateResult({
    required this.notificationResult,
    required this.notificationError,
  });

  final AdminNotificationResult? notificationResult;
  final String? notificationError;
}

class _CalendarEntry {
  final List<Gara> gare;
  final String? packageId;
  final bool suggested;

  _CalendarEntry._({
    required this.gare,
    required this.packageId,
    required this.suggested,
  });

  // ignore: unused_element
  factory _CalendarEntry.single(Gara gara) {
    return _CalendarEntry._(
      gare: [gara],
      packageId: null,
      suggested: false,
    );
  }

  // ignore: unused_element
  factory _CalendarEntry.package({
    required List<Gara> gare,
    String? packageId,
    required bool suggested,
  }) {
    return _CalendarEntry._(
      gare: gare,
      packageId: packageId,
      suggested: suggested,
    );
  }

  bool get isPackage => gare.length > 1;

  DateTime? get startDate {
    for (final gara in gare) {
      final date = DateTime.tryParse(gara.dataGara);
      if (date != null) return date;
    }
    return null;
  }

  DateTime? get endDate {
    for (final gara in gare.reversed) {
      final end = DateTime.tryParse(gara.dataGaraFine);
      if (end != null) return end;
      final start = DateTime.tryParse(gara.dataGara);
      if (start != null) return start;
    }
    return null;
  }

  String get title {
    if (gare.isEmpty) return 'Pacchetto gare';
    if (gare.length == 1) return gare.first.titolo;

    final cleaned = gare
        .map((gara) => _cleanTitle(gara.titolo))
        .where((title) => title.isNotEmpty)
        .toList();
    if (cleaned.isEmpty) return gare.first.titolo;

    final firstTokens = cleaned.first.split(' ');
    var commonLength = firstTokens.length;
    for (final title in cleaned.skip(1)) {
      final tokens = title.split(' ');
      var i = 0;
      while (i < commonLength &&
          i < tokens.length &&
          firstTokens[i] == tokens[i]) {
        i++;
      }
      commonLength = i;
    }

    if (commonLength >= 2) {
      return firstTokens.take(commonLength).join(' ');
    }
    return cleaned.first;
  }

  static String _cleanTitle(String value) {
    var title = value.trim();
    final patterns = [
      RegExp(r'\bSabato\b', caseSensitive: false),
      RegExp(r'\bDomenica\b', caseSensitive: false),
      RegExp(r'\bVenerd[iì]\b', caseSensitive: false),
      RegExp(r'\b1a giornata\b', caseSensitive: false),
      RegExp(r'\b2a giornata\b', caseSensitive: false),
      RegExp(r'\b3a giornata\b', caseSensitive: false),
      RegExp(r'\bprima giornata\b', caseSensitive: false),
      RegExp(r'\bseconda giornata\b', caseSensitive: false),
      RegExp(r'\bterza giornata\b', caseSensitive: false),
    ];
    for (final pattern in patterns) {
      title = title.replaceAll(pattern, '');
    }
    title = title.replaceAll(RegExp(r'\s+[-–—]\s*$'), '');
    return title.trim().replaceAll(RegExp(r'\s+'), ' ');
  }
}

enum _AssignmentFilter {
  all,
  disponibilita,
  designato,
}

enum _CalendarPeriod {
  upcoming,
  past,
}

enum _CalendarMenuAction {
  refresh,
  help,
  home,
}
