import 'package:flutter/material.dart';

import '../app/language.dart';
import '../components/pickup_request.dart';
import '../components/report_photo.dart';
import '../components/profile_surface.dart';
import '../models/item_report.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'chat_screen.dart';
import 'item_details_screen.dart';
import 'profile_screen.dart';
import '../app/messages.dart';

part 'match_details_screen.dart';

class MatchesScreen extends StatefulWidget {
  const MatchesScreen({super.key, required this.api, this.initialLostItemId});

  final LostlyApiService api;
  final String? initialLostItemId;

  @override
  State<MatchesScreen> createState() => _MatchesScreenState();
}

class _MatchesScreenState extends State<MatchesScreen> {
  late Future<MatchList> _matches = widget.api.getMatches();
  late String? _selectedReportId = widget.initialLostItemId;

  Future<void> _refresh() async {
    final next = widget.api.getMatches();
    setState(() {
      _matches = next;
    });
    try {
      await next;
    } on LostlyApiException {
      // FutureBuilder displays the retry action.
    }
  }

  Future<void> _showHelp() => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: const LocalizedText('Kako rade poklapanja?', 'How matches work'),
      content: const LocalizedText(
        'Procjena upoređuje kategoriju, boju, vrijeme, lokaciju, opis i zajednicu. Ona pokazuje sličnost prijava, ali ne potvrđuje vlasništvo.',
        'The estimate compares category, color, time, location, description and community. It indicates similarity between reports, but does not prove ownership.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const LocalizedText('Razumijem', 'Got it'),
        ),
      ],
    ),
  );

  Future<void> _openDetails(MatchDetails match) async {
    await context.open<bool>(
      MatchDetailsScreen(
        api: widget.api,
        matchId: match.id,
        initialMatch: match,
      ),
    );
    if (mounted) await _refresh();
  }

  Future<void> _addDetails(MatchLostItem report) async {
    try {
      final item = await widget.api.getMyReport(report.id);
      if (!mounted || item == null) return;
      await context.open(
        MyReportScreen(report: item, apiService: widget.api, editOnOpen: true),
      );
      if (mounted) await _refresh();
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    }
  }

  Future<void> _showFoundReports(MatchLostItem report) async {
    try {
      final lostReport = await widget.api.getMyReport(report.id);
      if (!mounted || lostReport == null) return;
      context.open(
        _FoundReportsScreen(api: widget.api, category: lostReport.category),
      );
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    appBar: AppBar(
      leading: const BackButton(),
      title: const LocalizedText(
        'Poklapanja',
        'Matches',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      actions: [
        IconButton(
          tooltip: context.tr('Kako rade poklapanja?', 'How matches work'),
          onPressed: _showHelp,
          icon: const Icon(Icons.help_outline),
        ),
      ],
    ),
    body: FutureBuilder<MatchList>(
      future: _matches,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const LocalizedText(
                  'Poklapanja trenutno nisu dostupna.',
                  'Matches are unavailable right now.',
                ),
                TextButton(
                  onPressed: _refresh,
                  child: const LocalizedText('Pokušaj ponovo', 'Try again'),
                ),
              ],
            ),
          );
        }
        final data = snapshot.requireData;
        final reports = data.reports;
        if (reports.isEmpty && data.matches.isEmpty) return const _NoReports();
        final showAll = reports.length > 1 && data.matches.isNotEmpty;
        final selected =
            reports.where((item) => item.id == _selectedReportId).firstOrNull ??
            (showAll ? null : reports.firstOrNull);
        final matches = selected == null
            ? data.matches
            : data.matches
                  .where((match) => match.ownedReport.id == selected.id)
                  .toList();
        return RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
            children: [
              if (reports.isNotEmpty)
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    spacing: 10,
                    children: [
                      if (showAll)
                        _ReportFilter(
                          title: context.tr('Sva', 'All'),
                          count: data.matches.length,
                          selected: selected == null,
                          onTap: () => setState(() => _selectedReportId = null),
                        ),
                      for (final item in reports)
                        _ReportFilter(
                          title: item.title,
                          count: item.matchCount,
                          color: item.isFound
                              ? LostlyColors.found
                              : LostlyColors.lost,
                          selected: item.id == selected?.id,
                          onTap: () =>
                              setState(() => _selectedReportId = item.id),
                        ),
                    ],
                  ),
                ),
              const SizedBox(height: 16),
              const _InfoBanner(),
              const SizedBox(height: 16),
              if (matches.isEmpty && selected?.isFound == true)
                const Center(
                  child: LocalizedText(
                    'Nema mogućih poklapanja.',
                    'No possible matches.',
                  ),
                )
              else if (matches.isEmpty && selected != null)
                _EmptyMatches(
                  report: selected,
                  onAddDetails: () => _addDetails(selected),
                  onSearch: () => _showFoundReports(selected),
                )
              else
                for (final match in matches) ...[
                  _MatchCard(
                    key: ValueKey('match-card-${match.id}'),
                    match: match,
                    showOwnedReport: selected == null,
                    onTap: () => _openDetails(match),
                  ),
                  const SizedBox(height: 16),
                ],
            ],
          ),
        );
      },
    ),
  );
}

class _ReportFilter extends StatelessWidget {
  const _ReportFilter({
    required this.title,
    required this.count,
    this.color,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final int count;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 280, minHeight: 48),
    child: Material(
      color: selected ? LostlyColors.graphite : context.panelColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (color != null) ...[
                Icon(Icons.circle, size: 9, color: color),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: selected ? Colors.white : context.panelText,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (count > 0)
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: LostlyColors.signal,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        color: LostlyColors.graphite,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                )
              else
                Text(
                  '0',
                  style: TextStyle(
                    color: selected ? Colors.white70 : context.panelMuted,
                    fontSize: 11,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: context.isDark
          ? Theme.of(context).colorScheme.surfaceContainerHighest
          : const Color(0xFFE2E5E8),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        Icon(Icons.balance_outlined, color: context.panelMuted, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            context.tr(
              'Poklapanje je procjena sličnosti, ne dokaz vlasništva. Provjerite detalje prije susreta.',
              'A match estimates similarity, not ownership. Check the details before meeting.',
            ),
            style: TextStyle(
              color: context.panelMuted,
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}

class _MatchCard extends StatelessWidget {
  const _MatchCard({
    super.key,
    required this.match,
    required this.onTap,
    required this.showOwnedReport,
  });

  final MatchDetails match;
  final VoidCallback onTap;
  final bool showOwnedReport;

  MatchReason? _reason(String key) =>
      match.reasons.where((reason) => reason.criterion == key).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final percent = match.similarityPercent ?? 0;
    final sameCommunity = _reason('community')?.matched == true;
    final sameEvent = _reason('event')?.matched == true;
    final distance = _reason('location')?.distanceMeters;
    final place =
        match.candidate.communityName ??
        match.candidate.location ??
        context.tr('Lokacija nije navedena', 'Location not provided');
    final communityName =
        match.candidate.communityName ??
        match.candidate.eventTitle ??
        context.tr('zajednica', 'community');
    final datePriority =
        _reason('date')?.detail ??
        context.tr('vremensko poklapanje', 'time overlap');
    final newMatch = {'new', 'pending'}.contains(match.status.toLowerCase());
    return ProfileSurface(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              if (showOwnedReport)
                Text(
                  context.tr(
                    'Vaša prijava: ${match.ownedReport.title}',
                    'Your report: ${match.ownedReport.title}',
                  ),
                  style: Theme.of(context).textTheme.bodySmall,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _ScoreBlocks(percent: percent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              context.tr(
                                percent >= 80
                                    ? 'Vrlo slično'
                                    : 'Djelimično slično',
                                percent >= 80
                                    ? 'Very similar'
                                    : 'Partially similar',
                              ),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            if (newMatch) const _NewBadge(),
                          ],
                        ),
                        Text(
                          match.isReportMatchSummary
                              ? match.candidate.reporter ??
                                    context.tr(
                                      'Poklapanje prijava',
                                      'Matching reports',
                                    )
                              : sameEvent
                              ? context.tr(
                                  'Prioritet: isti događaj',
                                  'Priority: same event',
                                )
                              : sameCommunity
                              ? context.tr(
                                  'Prioritet: ista zajednica',
                                  'Priority: same community',
                                )
                              : context.tr(
                                  'Prioritet: $datePriority',
                                  'Priority: $datePriority',
                                ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: context.panelMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _ItemGlyph(report: match.candidate),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 6,
                          children: [
                            _TypeLabel(found: !match.isFinder),
                            Text(
                              match.candidate.title,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8EAEC),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    place.toUpperCase(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: LostlyColors.graphite,
                                      fontSize: 10,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                Text(
                                  distance == null
                                      ? context.tr(
                                          'Lokacija prijave',
                                          'Report location',
                                        )
                                      : context.tr(
                                          '$distance m od vašeg mjesta',
                                          '$distance m from your location',
                                        ),
                                  style: TextStyle(
                                    color: context.panelMuted,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right, size: 18),
                    ],
                  ),
                ),
              ),
              if (match.reasons.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_reason('category')?.matched == true)
                      const _ReasonTag(
                        label: 'Kategorija',
                        english: 'Category',
                        icon: Icons.check,
                        color: Color(0xFFD8EEE6),
                      ),
                    if (_reason('color')?.matched == true)
                      const _ReasonTag(
                        label: 'Boja',
                        english: 'Color',
                        icon: Icons.check,
                        color: Color(0xFFD8EEE6),
                      ),
                    if (_reason('date')?.matched == true)
                      const _ReasonTag(
                        label: 'Isti dan',
                        english: 'Same day',
                        icon: Icons.check,
                        color: Color(0xFFD8EEE6),
                      ),
                    if ((_reason('description')?.wordCount ?? 0) > 0)
                      _ReasonTag(
                        label:
                            'Opis ${_reason('description')!.wordCount} riječi',
                        english:
                            'Description ${_reason('description')!.wordCount} words',
                        icon: Icons.notes_outlined,
                        color: const Color(0xFFE2E5E8),
                      ),
                    if (sameCommunity)
                      _ReasonTag(
                        label: 'Ista grupa, $communityName',
                        english: 'Same group, $communityName',
                        icon: Icons.groups_outlined,
                        color: const Color(0xFFDCE7FC),
                        foreground: const Color(0xFF2457C5),
                      ),
                    if (sameEvent)
                      _ReasonTag(
                        label: match.candidate.eventTitle ?? 'Isti događaj',
                        english: match.candidate.eventTitle ?? 'Same event',
                        icon: Icons.event_available_outlined,
                        color: LostlyColors.signalSoft,
                        foreground: LostlyColors.graphite,
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ScoreBlocks extends StatelessWidget {
  const _ScoreBlocks({required this.percent});

  final int percent;

  @override
  Widget build(BuildContext context) {
    final digits = percent.clamp(0, 100).toString().padLeft(2, '0').split('');
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final digit in digits)
          Container(
            width: 23,
            height: 32,
            margin: const EdgeInsets.only(right: 2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: LostlyColors.graphite,
              borderRadius: BorderRadius.circular(4),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                digit,
                style: const TextStyle(
                  color: Colors.white,
                  fontFamily: 'Barlow Condensed',
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
            ),
          ),
        Container(
          width: 22,
          height: 32,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: LostlyColors.graphite,
            borderRadius: BorderRadius.circular(4),
          ),
          child: const FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '%',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _NewBadge extends StatelessWidget {
  const _NewBadge();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: LostlyColors.signalSoft,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      child: const LocalizedText(
        'Novo',
        'New',
        style: TextStyle(
          color: LostlyColors.graphite,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );
}

class _TypeLabel extends StatelessWidget {
  const _TypeLabel({required this.found});

  final bool found;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: found ? LostlyColors.found : LostlyColors.lost,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      child: Text(
        context.tr(
          found ? 'PRONAĐENO' : 'IZGUBLJENO',
          found ? 'FOUND' : 'LOST',
        ),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 10,
          fontWeight: FontWeight.w900,
        ),
      ),
    ),
  );
}

class _ItemGlyph extends StatelessWidget {
  const _ItemGlyph({required this.report});

  final MatchReport report;

  @override
  Widget build(BuildContext context) => Container(
    width: 50,
    height: 50,
    decoration: BoxDecoration(
      color: report.colors.contains('brown')
          ? const Color(0xFFE5DED2)
          : const Color(0xFF2A2D30),
      borderRadius: BorderRadius.circular(9),
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(9),
      child: ReportPhoto(
        url: report.photoUrl,
        placeholder: Icon(
          _iconForCategory(report.category),
          color: report.colors.contains('brown')
              ? const Color(0xFF80664A)
              : Colors.white,
          size: 24,
        ),
      ),
    ),
  );

  IconData _iconForCategory(String? category) {
    final value = category?.toLowerCase() ?? '';
    if (value.contains('key') || value.contains('ključ')) {
      return Icons.key_outlined;
    }
    if (value.contains('phone') || value.contains('telefon')) {
      return Icons.smartphone_outlined;
    }
    if (value.contains('document') || value.contains('dokumen')) {
      return Icons.description_outlined;
    }
    if (value.contains('wallet') || value.contains('novčanik')) {
      return Icons.account_balance_wallet_outlined;
    }
    return Icons.inventory_2_outlined;
  }
}

class _ReasonTag extends StatelessWidget {
  const _ReasonTag({
    required this.label,
    required this.english,
    required this.icon,
    required this.color,
    this.foreground,
  });

  final String label;
  final String english;
  final IconData icon;
  final Color color;
  final Color? foreground;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: foreground ?? const Color(0xFF087A5C)),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              context.tr(label, english),
              style: TextStyle(
                color: foreground ?? const Color(0xFF28594B),
                fontSize: 10,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _EmptyMatches extends StatelessWidget {
  const _EmptyMatches({
    required this.report,
    required this.onAddDetails,
    required this.onSearch,
  });

  final MatchLostItem report;
  final VoidCallback onAddDetails;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(10, 34, 10, 12),
    child: Column(
      children: [
        const _LostTicket(),
        const SizedBox(height: 36),
        const Text(
          'Još nema poklapanja',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Barlow Condensed',
            fontSize: 25,
            fontWeight: FontWeight.w900,
          ),
        ),
        const SizedBox(height: 12),
        const LocalizedText(
          'Svaku novu prijavu pronađenog predmeta poredimo s vašom prijavom. Javit ćemo vam čim pronađemo nešto slično.',
          'Every new found-item report is compared with yours. We will let you know when something looks similar.',
          textAlign: TextAlign.center,
          style: TextStyle(color: LostlyColors.mutedText, height: 1.5),
        ),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: onAddDetails,
            style: FilledButton.styleFrom(
              backgroundColor: LostlyColors.graphite,
              foregroundColor: Colors.white,
              minimumSize: const Size.fromHeight(54),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(15),
              ),
            ),
            icon: const Icon(Icons.edit_outlined),
            label: const LocalizedText('Dodaj još detalja', 'Add more details'),
          ),
        ),
        const SizedBox(height: 12),
        TextButton(
          onPressed: onSearch,
          child: LocalizedText(
            'Pregledaj pronađene ${report.title}',
            'Browse found ${report.title}',
            style: const TextStyle(
              color: LostlyColors.graphite,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(height: 14),
        const LocalizedText(
          'Više detalja, poput boje priveska ili marke auta, znači tačnija poklapanja.',
          'More details, such as a keychain color or car make, can improve match estimates.',
          textAlign: TextAlign.center,
          style: TextStyle(color: LostlyColors.mutedText, fontSize: 11),
        ),
      ],
    ),
  );
}

class _LostTicket extends StatelessWidget {
  const _LostTicket();

  @override
  Widget build(BuildContext context) => Transform.rotate(
    angle: -0.08,
    child: Container(
      width: 150,
      padding: const EdgeInsets.fromLTRB(19, 13, 19, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(17),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 16,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [_TypeLabel(found: false), SizedBox(height: 8), _Barcode()],
      ),
    ),
  );
}

class _Barcode extends StatelessWidget {
  const _Barcode();

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 22,
    child: Row(
      children: [
        for (final width in const [
          1,
          2,
          1,
          3,
          1,
          2,
          1,
          4,
          1,
          2,
          1,
          3,
          1,
          2,
          2,
          1,
          3,
          1,
          2,
          1,
        ])
          Container(
            width: width.toDouble(),
            margin: const EdgeInsets.only(right: 1),
            color: LostlyColors.graphite,
          ),
      ],
    ),
  );
}

class _NoReports extends StatelessWidget {
  const _NoReports();

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.search_off_outlined, size: 48),
          const SizedBox(height: 14),
          const LocalizedText(
            'Nema otvorenih prijava.',
            'No open reports.',
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            context.tr(
              'Poklapanja će se pojaviti kada prijavite predmet.',
              'Matches will appear after you report an item.',
            ),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.panelMuted),
          ),
        ],
      ),
    ),
  );
}

class _FoundReportsScreen extends StatefulWidget {
  const _FoundReportsScreen({required this.api, required this.category});

  final LostlyApiService api;
  final String category;

  @override
  State<_FoundReportsScreen> createState() => _FoundReportsScreenState();
}

class _FoundReportsScreenState extends State<_FoundReportsScreen> {
  late Future<List<ItemReport>> _reports = widget.api.getReports(
    status: 'FOUND',
    category: widget.category,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    appBar: AppBar(
      title: Text(
        context.tr(
          'Pronađeno: ${context.categoryLabel(widget.category)}',
          'Found: ${context.categoryLabel(widget.category)}',
        ),
      ),
    ),
    body: FutureBuilder<List<ItemReport>>(
      future: _reports,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                _reports = widget.api.getReports(
                  status: 'FOUND',
                  category: widget.category,
                );
              }),
              child: const LocalizedText(
                'Pretraga nije dostupna. Pokušaj ponovo.',
                'Search is unavailable. Try again.',
              ),
            ),
          );
        }
        final reports = snapshot.requireData
            .where((report) => report.isFound)
            .toList();
        if (reports.isEmpty) {
          return const Center(
            child: LocalizedText(
              'Trenutno nema pronađenih prijava u ovoj kategoriji.',
              'There are no found reports in this category yet.',
              textAlign: TextAlign.center,
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: reports.length,
          separatorBuilder: (_, _) => const SizedBox(height: 9),
          itemBuilder: (context, index) {
            final report = reports[index];
            return ProfileSurface(
              child: ListTile(
                leading: const Icon(Icons.inventory_2_outlined),
                title: Text(report.title),
                subtitle: Text(report.location ?? report.category),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => context.open(
                  ItemDetailsScreen(report: report, api: widget.api),
                ),
              ),
            );
          },
        );
      },
    ),
  );
}
