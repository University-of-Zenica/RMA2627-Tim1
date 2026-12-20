import 'item_details_screen.dart';
import 'matches_screen.dart';
import '../app/language.dart';
import 'incident_receipt.dart';
import 'incident_screen.dart';

import 'package:flutter/material.dart';

import '../components/profile_surface.dart';
import '../components/report_photo.dart';
import '../models/item_report.dart';
import '../models/lostly_user.dart';
import '../navigation/lostly_navigation.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'chat_screen.dart';
import 'edit_profile_screen.dart';
import 'settings_screen.dart';
import 'admin_screen.dart';
import '../app/messages.dart';

part 'my_report_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.user,
    required this.apiService,
  });

  final LostlyUser user;
  final LostlyApiService apiService;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  late LostlyUser _user = widget.user;
  late Future<_ProfileData> _profile = _loadProfile();
  bool _showClosed = false;

  Future<_ProfileData> _loadProfile() async {
    final values = await Future.wait<Object>([
      widget.apiService.getMyReports(),
      widget.apiService.getProfileSummary(),
    ]);
    return _ProfileData(
      values[0] as List<ItemReport>,
      values[1] as ProfileSummary,
    );
  }

  void _reload() {
    final next = _loadProfile();
    setState(() {
      _profile = next;
    });
  }

  Future<void> _editProfile() async {
    final updatedUser = await Navigator.of(context).push<LostlyUser>(
      MaterialPageRoute<LostlyUser>(
        builder: (_) =>
            EditProfileScreen(user: _user, apiService: widget.apiService),
      ),
    );
    if (updatedUser != null && mounted) {
      setState(() => _user = updatedUser);
    }
  }

  void _openSettings() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(apiService: widget.apiService),
      ),
    );
  }

  Future<void> _showProfileList(
    String title,
    List<String> entries,
  ) => showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(
        shrinkWrap: true,
        children: [
          ListTile(
            title: Text(
              title,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
          if (entries.isEmpty)
            const ListTile(title: LocalizedText('Nema unosa.', 'No entries.')),
          for (final entry in entries) ListTile(title: Text(entry)),
        ],
      ),
    ),
  );

  Future<void> _openReport(ItemReport report) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) =>
            MyReportScreen(report: report, apiService: widget.apiService),
      ),
    );
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    body: SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          final next = _loadProfile();
          setState(() {
            _profile = next;
          });
          try {
            await next;
          } on LostlyApiException {
            // The FutureBuilder displays the retry action.
          }
        },
        child: FutureBuilder<_ProfileData>(
          future: _profile,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(24),
                children: [
                  const SizedBox(height: 180),
                  const Center(
                    child: LocalizedText(
                      'Profil se trenutno ne može učitati.',
                      'Could not load the profile.',
                    ),
                  ),
                  Center(
                    child: TextButton(
                      onPressed: _reload,
                      child: const LocalizedText('Pokušaj ponovo', 'Try again'),
                    ),
                  ),
                ],
              );
            }
            if (!snapshot.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final data = snapshot.data!;
            final reports = data.reports
                .where((report) => report.isClosed == _showClosed)
                .toList();
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (_user.isAdmin)
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute(
                            builder: (_) => AdminScreen(
                              user: _user,
                              api: widget.apiService,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.admin_panel_settings_outlined),
                        label: const LocalizedText(
                          'Administracija',
                          'Administration',
                        ),
                      ),
                    IconButton(
                      tooltip: context.tr('Postavke', 'Settings'),
                      onPressed: _openSettings,
                      icon: const Icon(Icons.settings_outlined, size: 28),
                    ),
                  ],
                ),
                Row(
                  children: [
                    ProfileAvatar(
                      name: _user.name,
                      image: profileAvatarImage(_user.avatar),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _user.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Barlow Condensed',
                              fontSize: 30,
                              height: 1.05,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Text(
                            [
                              ?_user.city,
                              if (_user.createdAt case final date?)
                                context.tr(
                                  'članstvo od ${date.year}.',
                                  'member since ${date.year}',
                                ),
                            ].join(', '),
                            style: TextStyle(
                              color: context.panelMuted,
                              fontSize: 15,
                            ),
                          ),
                          TextButton(
                            onPressed: _editProfile,
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 30),
                              alignment: Alignment.centerLeft,
                              foregroundColor: context.panelText,
                              textStyle: const TextStyle(
                                decoration: TextDecoration.underline,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const LocalizedText(
                              'Uredi profil',
                              'Edit profile',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatPill(
                      icon: Icons.volunteer_activism_outlined,
                      label: context.tr(
                        _returnedLabel(data.summary.returned),
                        '${data.summary.returned} returned',
                      ),
                      color: const Color(0xFFD8EEE7),
                      foreground: LostlyColors.found,
                    ),
                    _StatPill(
                      label: context.tr(
                        _activeLabel(
                          data.reports
                              .where((report) => !report.isClosed)
                              .length,
                        ),
                        '${data.reports.where((report) => !report.isClosed).length} active',
                      ),
                      color: Theme.of(context).colorScheme.surfaceContainerHigh,
                      foreground: context.panelMuted,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: _SummaryCard(
                        icon: Icons.groups,
                        label: context.tr('Zajednice', 'Communities'),
                        value: data.summary.communities,
                        onTap: () => _showProfileList(
                          context.tr('Zajednice', 'Communities'),
                          data.summary.communityNames,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 7,
                      child: _SummaryCard(
                        icon: Icons.shield_outlined,
                        label: context.tr(
                          'Sigurnosne prijave',
                          'Safety reports',
                        ),
                        value: data.summary.incidents,
                        onTap: () =>
                            openSafetyReports(context, widget.apiService),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    children: [
                      _ReportTab(
                        label:
                            '${context.tr('Aktivne', 'Active')} ${data.reports.where((report) => !report.isClosed).length}',
                        selected: !_showClosed,
                        onTap: () => setState(() => _showClosed = false),
                      ),
                      _ReportTab(
                        label:
                            '${context.tr('Zatvorene', 'Closed')} ${data.reports.where((report) => report.isClosed).length}',
                        selected: _showClosed,
                        onTap: () => setState(() => _showClosed = true),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                if (reports.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 36),
                    child: Center(
                      child: Text(
                        _showClosed
                            ? context.tr(
                                'Još nemate zatvorenih prijava.',
                                'No closed reports yet.',
                              )
                            : context.tr(
                                'Nemate aktivnih prijava.',
                                'No active reports.',
                              ),
                        style: TextStyle(color: context.panelMuted),
                      ),
                    ),
                  )
                else
                  for (final report in reports)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _ProfileReportCard(
                        report: report,
                        onTap: () => _openReport(report),
                      ),
                    ),
              ],
            );
          },
        ),
      ),
    ),
    bottomNavigationBar: FutureBuilder<_ProfileData>(
      future: _profile,
      builder: (context, snapshot) => LostlyNavigation(
        apiService: widget.apiService,
        selectedIndex: 4,
        unreadMessages: snapshot.data?.summary.unreadMessages ?? 0,
        user: _user,
        onReturn: _reload,
      ),
    ),
  );
}

class _ProfileData {
  const _ProfileData(this.reports, this.summary);

  final List<ItemReport> reports;
  final ProfileSummary summary;
}

class _StatPill extends StatelessWidget {
  const _StatPill({
    required this.label,
    required this.color,
    required this.foreground,
    this.icon,
  });

  final String label;
  final Color color;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(24),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 18, color: foreground),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            label,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: foreground, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final int value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ProfileSurface(
    radius: 14,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 23),
            const SizedBox(width: 8),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  '$label $value',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _ReportTab extends StatelessWidget {
  const _ReportTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? context.panelColor : Colors.transparent,
          borderRadius: BorderRadius.circular(16),
          boxShadow: selected
              ? const [
                  BoxShadow(
                    color: Color(0x10000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: selected ? context.panelText : context.panelMuted,
          ),
        ),
      ),
    ),
  );
}

class _ProfileReportCard extends StatelessWidget {
  const _ProfileReportCard({required this.report, required this.onTap});

  final ItemReport report;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = report.isFound ? LostlyColors.found : LostlyColors.lost;
    return ProfileSurface(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const _TicketHole(),
                  const SizedBox(width: 9),
                  _ItemIcon(report: report, size: 56),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 3,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _StatusTag(
                              label: report.isFound
                                  ? context.tr('PRONAĐENO', 'FOUND')
                                  : context.tr('IZGUBLJENO', 'LOST'),
                              color: color,
                            ),
                            Text(
                              _dateLabel(context, report.createdAt),
                              style: TextStyle(color: context.panelMuted),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        Text(
                          report.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              Divider(height: 24, color: context.panelOutline),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        report.code,
                        style: TextStyle(
                          fontFamily: 'Barlow Condensed',
                          color: context.panelMuted,
                          fontSize: 15,
                          letterSpacing: .8,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 3,
                      child: Wrap(
                        alignment: WrapAlignment.end,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (report.isClosed)
                            _StatusTag(
                              label: _closedLabel(
                                context,
                                report.closedReason,
                              ).toUpperCase(),
                              color: profileMint,
                              foreground: LostlyColors.found,
                            )
                          else if (report.matchCount == 0)
                            const LocalizedText(
                              'Bez poklapanja',
                              'No matches',
                              style: TextStyle(
                                color: LostlyColors.mutedText,
                                fontSize: 12,
                              ),
                            )
                          else ...[
                            _StatusTag(
                              label: '${report.matchCount}',
                              icon: Icons.join_inner,
                              color: const Color(0xFFFFE49B),
                              foreground: LostlyColors.graphite,
                            ),
                            if (report.requestStatus case final status?)
                              _StatusTag(
                                label: _requestLabel(context, status),
                                color: const Color(0xFFFFE49B),
                                foreground: const Color(0xFF594300),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ItemIcon extends StatelessWidget {
  const _ItemIcon({required this.report, required this.size});

  final ItemReport report;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: report.category.toLowerCase().contains('ključ')
            ? const [Color(0xFFE1E8ED), Color(0xFFCBD7E0)]
            : const [Color(0xFF7F8284), Color(0xFF292C2F), Color(0xFF292C2F)],
      ),
      borderRadius: BorderRadius.circular(size * .2),
    ),
    clipBehavior: Clip.antiAlias,
    child: ReportPhoto(
      url: report.photoUrl,
      placeholder: Icon(
        report.category.toLowerCase().contains('ključ')
            ? Icons.key
            : report.category.toLowerCase().contains('telefon')
            ? Icons.smartphone
            : report.category.toLowerCase().contains('dokument')
            ? Icons.badge_outlined
            : Icons.account_balance_wallet_outlined,
        color: report.category.toLowerCase().contains('ključ')
            ? const Color(0xFF536A78)
            : const Color(0xFFD7DADD),
        size: size * .5,
      ),
    ),
  );
}

class _StatusTag extends StatelessWidget {
  const _StatusTag({
    required this.label,
    required this.color,
    this.foreground = Colors.white,
    this.icon,
  });

  final String label;
  final Color color;
  final Color foreground;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(7),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 17, color: foreground),
          const SizedBox(width: 5),
        ],
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: foreground,
              fontFamily: foreground == Colors.white
                  ? 'Barlow Condensed'
                  : 'Barlow',
              fontWeight: FontWeight.w700,
              fontSize: 13,
              letterSpacing: foreground == Colors.white ? .6 : 0,
            ),
          ),
        ),
      ],
    ),
  );
}

class _TicketHole extends StatelessWidget {
  const _TicketHole();

  @override
  Widget build(BuildContext context) => Container(
    width: 14,
    height: 14,
    margin: const EdgeInsets.only(top: 8),
    decoration: BoxDecoration(
      color: context.pageCanvas,
      shape: BoxShape.circle,
      border: Border.all(color: context.panelOutline, width: 3),
    ),
  );
}

String _dateTimeLabel(BuildContext context, DateTime date) {
  final time = TimeOfDay.fromDateTime(date.toLocal());
  final label = MaterialLocalizations.of(context)
      .formatTimeOfDay(time, alwaysUse24HourFormat: true);
  return '${_dateLabel(context, date)}, $label';
}

String _incidentDateLabel(BuildContext context, ItemReport report) {
  final date = DateTime.tryParse(report.occurredOn ?? '');
  if (date == null) return _dateTimeLabel(context, report.createdAt);
  return [
    DateUtils.isSameDay(date, DateTime.now())
        ? context.tr('Danas', 'Today')
        : MaterialLocalizations.of(context).formatCompactDate(date),
    if (report.occurredTime == 'morning')
      context.tr('ujutro', 'morning')
    else if (report.occurredTime case final time?)
      context.tr('oko $time', 'around $time'),
  ].join(', ');
}

String _locationCode(String location) => location.characters
    .take(3)
    .toString()
    .toUpperCase()
    .replaceAll('Š', 'S')
    .replaceAll('Č', 'C')
    .replaceAll('Ć', 'C')
    .replaceAll('Ž', 'Z')
    .replaceAll('Đ', 'D');

String _dateLabel(BuildContext context, DateTime date) {
  final local = date.toLocal();
  if (local.year == DateTime.now().year &&
      local.month == DateTime.now().month &&
      local.day == DateTime.now().day) {
    return context.tr('Danas', 'Today');
  }
  return '${local.day.toString().padLeft(2, '0')}. ${local.month.toString().padLeft(2, '0')}.';
}

String _closedLabel(BuildContext context, String? reason) => switch (reason) {
  'MODERATION_REMOVED' => context.tr('Uklonjen', 'Removed'),
  'STOLEN' => context.tr('Ukraden', 'Stolen'),
  'RETURNED_THROUGH_LOSTLY' => context.tr('Vraćen', 'Returned'),
  'FOUND_MYSELF' => context.tr('Pronađen', 'Found'),
  'NO_LONGER_LOOKING' => context.tr('Zatvoren', 'Closed'),
  _ => context.tr('Zatvoren', 'Closed'),
};

String _returnedLabel(int count) =>
    count == 1 ? '1 predmet vraćen' : '$count predmeta vraćeno';

String _activeLabel(int count) => switch (count) {
  1 => '1 aktivna prijava',
  2 || 3 || 4 => '$count aktivne prijave',
  _ => '$count aktivnih prijava',
};

String _pickupStatus(BuildContext context, String? status) => switch (status) {
  'PENDING' => context.tr('Čeka odgovor', 'Awaiting response'),
  'ACCEPTED' => context.tr('Zahtjev prihvaćen', 'Request accepted'),
  'REJECTED' => context.tr('Zahtjev odbijen', 'Request declined'),
  'CANCELED' => context.tr('Zahtjev otkazan', 'Request cancelled'),
  _ => status ?? context.tr('Status nije dostupan', 'Status unavailable'),
};

String _requestLabel(BuildContext context, String status) => status == 'PENDING'
    ? context.tr('Zahtjev poslan', 'Request sent')
    : _pickupStatus(context, status);
