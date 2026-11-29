import 'package:flutter/material.dart';

import '../config/app_config.dart';
import '../constants/help_content.dart';
import '../services/notion_service.dart';
import '../utils/notion_user.dart';
import '../widgets/standard_app_bar_actions.dart';
import 'expense_estimate_page.dart';
import 'inventory_page.dart';
import 'statistiche_page.dart';

class AdminDashboardPage extends StatefulWidget {
  const AdminDashboardPage({
    super.key,
    required this.loggedUser,
    this.notionService,
  });

  final Map<String, dynamic> loggedUser;
  final NotionService? notionService;

  @override
  State<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends State<AdminDashboardPage> {
  late final NotionService _notion;

  @override
  void initState() {
    super.initState();
    _notion = widget.notionService ??
        NotionService(databaseId: AppConfig.currentRaceDatabaseId);
  }

  void _open(Widget page) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    if (!isNotionAdmin(widget.loggedUser)) {
      return const Scaffold(
        body: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Questa sezione è riservata agli amministratori.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Centro di controllo Admin'),
        actions: standardAppBarActions(
          context,
          helpTitle: 'Centro di controllo Admin',
          helpContent: HelpContent.adminDashboard,
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final horizontal = constraints.maxWidth >= 980 ? 28.0 : 16.0;
            return ListView(
              padding: EdgeInsets.fromLTRB(horizontal, 18, horizontal, 32),
              children: [
                _AdminTools(
                  loggedUser: widget.loggedUser,
                  notionService: _notion,
                  onOpen: _open,
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AdminTools extends StatelessWidget {
  const _AdminTools({
    required this.loggedUser,
    required this.notionService,
    required this.onOpen,
  });

  final Map<String, dynamic> loggedUser;
  final NotionService notionService;
  final ValueChanged<Widget> onOpen;

  @override
  Widget build(BuildContext context) {
    final actions = [
      (
        Icons.inventory_2_outlined,
        'Inventario',
        'Gestisci apparecchiature e documenti',
        const Color(0xFF0A66C2),
        () => onOpen(
              InventoryPage(
                loggedUser: loggedUser,
                notionService: notionService,
              ),
            ),
      ),
      (
        Icons.calculate_outlined,
        'Preventivi',
        'Simula il costo di una gara',
        const Color(0xFF176B42),
        () => onOpen(ExpenseEstimatePage(loggedUser: loggedUser)),
      ),
      (
        Icons.insights_outlined,
        'Statistiche associazione',
        'Analizza attività e servizi',
        const Color(0xFF087E8B),
        () => onOpen(
              StatistichePage(
                loggedUser: loggedUser,
                adminOnly: true,
              ),
            ),
      ),
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: _panelDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _PanelTitle(
            icon: Icons.admin_panel_settings_outlined,
            title: 'Strumenti amministrativi',
            subtitle: 'Funzioni riservate agli amministratori',
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 640 ? 3 : 2;
              const spacing = 10.0;
              final tileWidth =
                  (constraints.maxWidth - spacing * (columns - 1)) / columns;
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: actions
                    .map(
                      (action) => SizedBox(
                        width: tileWidth,
                        child: _QuickActionTile(
                          icon: action.$1,
                          title: action.$2,
                          subtitle: action.$3,
                          color: action.$4,
                          onTap: action.$5,
                        ),
                      ),
                    )
                    .toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _QuickActionTile extends StatelessWidget {
  const _QuickActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(15),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(15),
          child: Container(
            constraints: const BoxConstraints(minHeight: 112),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: color.withValues(alpha: 0.22)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(icon, color: color, size: 21),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.arrow_forward_rounded,
                      color: color,
                      size: 19,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFF52657B),
                    fontSize: 11,
                    height: 1.2,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _PanelTitle extends StatelessWidget {
  const _PanelTitle({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: const Color(0xFF0A66C2)),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                subtitle,
                style: const TextStyle(
                  color: Color(0xFF52657B),
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

BoxDecoration _panelDecoration() {
  return BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(19),
    border: Border.all(color: const Color(0xFFDCE8F6)),
    boxShadow: const [
      BoxShadow(
        color: Color(0x10000000),
        blurRadius: 14,
        offset: Offset(0, 5),
      ),
    ],
  );
}
