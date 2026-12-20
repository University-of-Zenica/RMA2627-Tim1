import 'package:flutter/material.dart';

import '../app/language.dart';
import '../components/profile_surface.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'admin_users_screen.dart';
import 'admin_report_detail.dart';
import '../app/messages.dart';

String moderationReason(BuildContext context, String reason) =>
    switch (reason) {
      'PERSONAL_DATA' => context.tr(
        'Lični podaci na fotografiji',
        'Personal data in photo',
      ),
      'FAKE_REPORT' => context.tr('Lažna prijava', 'Fake report'),
      'SPAM' => 'Spam',
      'WRONG_CATEGORY' => context.tr('Pogrešna kategorija', 'Wrong category'),
      'INAPPROPRIATE_CONTENT' => context.tr(
        'Neprimjeren sadržaj',
        'Inappropriate content',
      ),
      'OTHER' => context.tr('Ostalo', 'Other'),
      _ => reason,
    };

String adminReportCount(BuildContext context, Object? count) =>
    '$count ${context.tr('prijava', 'reports')}';

class AdminModerationScreen extends StatefulWidget {
  const AdminModerationScreen({super.key, required this.api, this.onChanged});
  final LostlyApiService api;
  final VoidCallback? onChanged;

  @override
  State<AdminModerationScreen> createState() => _AdminModerationScreenState();
}

class _AdminModerationScreenState extends State<AdminModerationScreen> {
  late Future<Map<String, dynamic>> _future = widget.api.adminRequest(
    'GET',
    '/admin/moderation',
  );
  bool resolved = false;
  String? reason;

  Future<void> reload() async {
    setState(() {
      _future = widget.api.adminRequest('GET', '/admin/moderation');
    });
    await _future;
    if (mounted) widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _future,
    builder: (context, snapshot) {
      if (snapshot.hasError) {
        return Center(
          child: TextButton(
            onPressed: reload,
            child: Text(context.tr('Pokušaj ponovo', 'Try again')),
          ),
        );
      }
      if (!snapshot.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final reports = adminRows(snapshot.data!['reports']);
      final pending = reports.where((r) => r['status'] == 'OPEN').length;
      final visible = reports.where(
        (r) =>
            (r['status'] == 'RESOLVED') == resolved &&
            (reason == null ||
                adminRows(r['reasons']).any((r) => r['reason'] == reason)),
      );
      return RefreshIndicator(
        onRefresh: reload,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            AdminTabs(
              active: context.tr('Za pregled $pending', 'Pending $pending'),
              resolved: context.tr('Riješeno', 'Resolved'),
              selected: resolved,
              onChanged: (value) => setState(() => resolved = value),
            ),
            const SizedBox(height: 12),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final value in [
                    null,
                    'PERSONAL_DATA',
                    'FAKE_REPORT',
                    'SPAM',
                    'WRONG_CATEGORY',
                    'INAPPROPRIATE_CONTENT',
                    'OTHER',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(
                          value == null
                              ? context.tr('Svi razlozi', 'All reasons')
                              : moderationReason(context, value),
                        ),
                        selected: reason == value,
                        onSelected: (_) => setState(() => reason = value),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            for (final report in visible)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: ProfileSurface(
                  child: InkWell(
                    onTap: () async {
                      final changed = await Navigator.push<bool>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => _ModerationDetail(
                            api: widget.api,
                            report: report,
                          ),
                        ),
                      );
                      if (changed == true && mounted) await reload();
                    },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: _ReportSummary(report: report),
                    ),
                  ),
                ),
              ),
            if (visible.isEmpty)
              Padding(
                padding: const EdgeInsets.all(24),
                child: Center(
                  child: Text(
                    context.tr(
                      'Nema prijavljenih objava.',
                      'No reported posts.',
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

List<Map<String, dynamic>> adminRows(Object? value) => (value as List? ?? [])
    .map((row) => Map<String, dynamic>.from(row as Map))
    .toList();

class AdminTabs extends StatelessWidget {
  const AdminTabs({
    super.key,
    required this.active,
    required this.resolved,
    required this.selected,
    required this.onChanged,
  });
  final String active, resolved;
  final bool selected;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Padding(
      padding: const EdgeInsets.all(4),
      child: Row(
        children: [
          for (final value in [false, true])
            Expanded(
              child: Material(
                color: selected == value
                    ? context.panelColor
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                elevation: selected == value ? 2 : 0,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => onChanged(value),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    child: Text(
                      value ? resolved : active,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

class _ReportSummary extends StatelessWidget {
  const _ReportSummary({required this.report, this.detail = false});
  final Map<String, dynamic> report;
  final bool detail;

  @override
  Widget build(BuildContext context) {
    final found = report['type'] == 'FOUND';
    final reasons = adminRows(report['reasons']);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: detail ? 76 : 56,
          height: detail ? 76 : 56,
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(
            detail ? Icons.visibility_off_outlined : Icons.inventory_2_outlined,
            color: context.panelMuted,
            size: 28,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Badge(
                    found
                        ? context.tr('PRONAĐENO', 'FOUND')
                        : context.tr('IZGUBLJENO', 'LOST'),
                    found ? LostlyColors.found : LostlyColors.lost,
                    Colors.white,
                  ),
                  _Badge(
                    adminReportCount(context, report['reportCount']),
                    LostlyColors.lostSoft,
                    const Color(0xFFA92A14),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Text(
                report['title']?.toString() ?? '',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!detail && reasons.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 5),
                  child: Text(
                    moderationReason(
                      context,
                      reasons.first['reason'].toString(),
                    ),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              if (detail && report['location'] != null)
                Text(
                  report['location'].toString(),
                  style: TextStyle(color: context.panelMuted),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.label, this.background, this.foreground);
  final String label;
  final Color background, foreground;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      label,
      style: TextStyle(
        color: foreground,
        fontWeight: FontWeight.w700,
        fontSize: 12,
      ),
    ),
  );
}

class _ModerationDetail extends StatefulWidget {
  const _ModerationDetail({required this.api, required this.report});
  final LostlyApiService api;
  final Map<String, dynamic> report;
  @override
  State<_ModerationDetail> createState() => _ModerationDetailState();
}

class _ModerationDetailState extends State<_ModerationDetail> {
  bool warn = true;
  bool busy = false;

  Future<void> resolve(String action) async {
    setState(() => busy = true);
    try {
      await widget.api.adminRequest(
        'POST',
        '/admin/moderation/${widget.report['id']}',
        body: {'action': action, 'warn': action == 'remove' && warn},
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        context.showMessage(adminErrorMessage(context, error));
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final open = r['status'] == 'OPEN';
    return Scaffold(
      appBar: profileAppBar(context.tr('Prijavljena objava', 'Reported post')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ProfileSurface(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ReportSummary(report: r, detail: true),
                  TextButton.icon(
                    onPressed: () =>
                        openAdminReport(context, widget.api, r['id'] as String),
                    icon: const Icon(Icons.visibility_outlined),
                    label: const LocalizedText('Pogledaj objavu', 'View post'),
                  ),
                  if (r['description'] != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Text(
                        r['description'].toString(),
                        style: TextStyle(
                          color: context.panelMuted,
                          fontSize: 16,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            context.tr('Razlozi prijave', 'Report reasons'),
            style: TextStyle(
              color: context.panelMuted,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          ProfileSurface(
            child: Column(
              children: [
                for (final reason in adminRows(r['reasons']))
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(
                      moderationReason(context, reason['reason'].toString()),
                    ),
                    trailing: Text(
                      reason['count'].toString(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            context.tr('Autor', 'Author'),
            style: TextStyle(
              color: context.panelMuted,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          ProfileSurface(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(r['author']?.toString() ?? ''),
              subtitle: Text(
                context.tr(
                  '${r['postCount'] ?? 0} objava, ${r['warningCount'] ?? 0} upozorenja',
                  '${r['postCount'] ?? 0} posts, ${r['warningCount'] ?? 0} warnings',
                ),
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: profileAppBar(context.tr('Korisnici', 'Users')),
                    body: AdminUsersScreen(
                      api: widget.api,
                      initialSearch: r['author']?.toString() ?? '',
                    ),
                  ),
                ),
              ),
            ),
          ),
          if (open)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: warn,
              controlAffinity: ListTileControlAffinity.leading,
              onChanged: busy ? null : (v) => setState(() => warn = v ?? false),
              title: Text(
                context.tr(
                  'Pri uklanjanju pošalji autoru upozorenje s razlogom',
                  'When removing, send the author a warning with the reason',
                ),
              ),
            ),
        ],
      ),
      bottomNavigationBar: open
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : () => resolve('dismiss'),
                        child: Text(
                          context.tr('Odbaci prijave', 'Dismiss reports'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        style: profileButtonStyle(
                          background: LostlyColors.lost,
                          foreground: Colors.white,
                        ),
                        onPressed: busy ? null : () => resolve('remove'),
                        child: Text(
                          context.tr('Ukloni objavu', 'Remove post'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
          : null,
    );
  }
}
