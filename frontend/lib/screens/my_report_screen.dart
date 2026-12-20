part of 'profile_screen.dart';

class MyReportScreen extends StatefulWidget {
  const MyReportScreen({
    super.key,
    required this.report,
    required this.apiService,
    this.showMatchesOnOpen = false,
    this.editOnOpen = false,
  });

  final ItemReport report;
  final LostlyApiService apiService;
  final bool showMatchesOnOpen;
  final bool editOnOpen;

  @override
  State<MyReportScreen> createState() => _MyReportScreenState();
}

class _MyReportScreenState extends State<MyReportScreen> {
  late ItemReport _report = widget.report;
  late Future<List<ReportMatch>> _matches = _loadMatches();
  ReportMatch? _returnMatch;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    if (widget.editOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _editReport();
      });
    }
    if (widget.showMatchesOnOpen) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _showInitialMatches(),
      );
    }
  }

  Future<void> _showInitialMatches() async {
    if (!mounted) return;
    try {
      final matches = await _matches;
      if (mounted &&
          matches.isNotEmpty &&
          ModalRoute.isCurrentOf(context) == true) {
        _showMatches(matches);
      }
    } on LostlyApiException {
      // The activity timeline already shows a retry action.
    }
  }

  Future<List<ReportMatch>> _loadMatches() async {
    final matches = await widget.apiService.getReportMatches(_report.id);
    _returnMatch = matches
        .where(
          (match) =>
              match.requestStatus == 'PENDING' ||
              match.requestStatus == 'ACCEPTED',
        )
        .firstOrNull;
    return matches;
  }

  Future<void> _editReport() async {
    final edited = await showModalBottomSheet<ItemReport>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) =>
          _EditReportSheet(report: _report, apiService: widget.apiService),
    );
    if (edited != null && mounted) setState(() => _report = edited);
  }

  Future<void> _closeReport() async {
    final returnMatch = _returnMatch;
    final reason = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _CloseReportSheet(
        report: _report,
        returnRecipient: returnMatch == null
            ? null
            : _report.isFound
            ? returnMatch.requester
            : returnMatch.reporter,
      ),
    );
    if (reason == null || !mounted) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.apiService.closeReport(reportId: _report.id, reason: reason);
      if (mounted) Navigator.of(context).pop(true);
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _deleteReport() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LocalizedText('Obrisati prijavu?', 'Delete report?'),
        content: const LocalizedText(
          'Prijava, njene fotografije i zahtjevi za preuzimanje bit će trajno obrisani.',
          'The report, its photos and pickup requests will be permanently deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const LocalizedText('Odustani', 'Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const LocalizedText('Obriši', 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.apiService.deleteReport(_report.id);
      if (mounted) Navigator.of(context).pop(true);
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _reportProblem() async {
    if (await reportProblem(context, widget.apiService, _report) == true &&
        mounted) {
      Navigator.pop(context, true);
    }
  }

  void _retryMatches() {
    final next = _loadMatches();
    setState(() {
      _matches = next;
    });
  }

  Future<void> _openChat(ReportMatch match) async {
    try {
      final chat = await widget.apiService.openChat(match.id);
      if (!mounted) return;
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ChatScreen(chat: chat, apiService: widget.apiService),
        ),
      );
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    }
  }

  Future<void> _answer(ReportMatch match, bool accept) async {
    Navigator.pop(context);
    try {
      await widget.apiService.answerPickup(
        _report.id,
        match.id,
        accept: accept,
      );
      if (!mounted) return;
      _retryMatches();
      context.showMessage(
        accept
            ? context.tr(
                'Zahtjev prihvaćen. Dogovorite preuzimanje.',
                'Request accepted. Arrange the pickup.',
              )
            : context.tr('Zahtjev odbijen.', 'Request declined.'),
      );
      if (accept) await _openChat(match);
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    }
  }

  /// The owner reviews a possible match and can ask the finder for it.
  Future<void> _openMatch(ReportMatch match) async {
    Navigator.pop(context);
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            MatchDetailsScreen(api: widget.apiService, matchId: match.id),
      ),
    );
    if (mounted) _retryMatches();
  }

  void _showMatches(List<ReportMatch> matches) {
    final open = !_report.isClosed;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReportMatchesSheet(
        matches: matches,
        onMessage: _openChat,
        onAnswer: open && _report.isFound ? _answer : null,
        onClaim: open && !_report.isFound ? _openMatch : null,
      ),
    );
  }

  Widget _pickupStep() => _TimelineStep(
    icon: Icons.circle,
    title: _report.isClosed
        ? _closedLabel(context, _report.closedReason)
        : 'Preuzimanje',
    subtitle: _report.isClosed
        ? context.tr('Prijava je zatvorena', 'Report is closed')
        : null,
    complete: _report.isClosed,
    last: true,
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    appBar: profileAppBar(
      context.tr('Moja prijava', 'My report'),
      actions: [
        if (!_report.isClosed)
          IconButton(
            tooltip: context.tr('Uredi prijavu', 'Edit report'),
            onPressed: _isSubmitting ? null : _editReport,
            icon: const Icon(Icons.edit_outlined),
          ),
        IconButton(
          tooltip: context.tr('Obriši prijavu', 'Delete report'),
          onPressed: _isSubmitting ? null : _deleteReport,
          icon: const Icon(Icons.delete_outline),
        ),
        const SizedBox(width: 8),
      ],
    ),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              children: [
                _ReportDetailCard(report: _report),
                TextButton.icon(
                  icon: const Icon(Icons.photo_library_outlined),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ItemDetailsScreen(
                        report: _report,
                        api: widget.apiService,
                        fromProfile: true,
                      ),
                    ),
                  ),
                  label: Text(
                    context.tr('Detalji i fotografije', 'Details and photos'),
                  ),
                ),
                const SizedBox(height: 24),
                const LocalizedText(
                  'Tok',
                  'Activity',
                  style: TextStyle(
                    fontFamily: 'Barlow Condensed',
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 10),
                _TimelineStep(
                  icon: Icons.check,
                  title: context.tr('Objavljeno', 'Published'),
                  subtitle: _dateTimeLabel(context, _report.createdAt),
                  complete: true,
                ),
                FutureBuilder<List<ReportMatch>>(
                  future: _matches,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return Column(
                        children: [
                          _TimelineStep(
                            icon: Icons.search,
                            title: context.tr(
                              'Moguća poklapanja',
                              'Possible matches',
                            ),
                            subtitle: context.tr(
                              'Tražimo odgovarajuće prijave',
                              'Looking for matching reports',
                            ),
                          ),
                          _pickupStep(),
                        ],
                      );
                    }
                    if (snapshot.hasError) {
                      return Column(
                        children: [
                          _TimelineStep(
                            icon: Icons.refresh,
                            title: context.tr(
                              'Poklapanja nisu dostupna',
                              'Matches unavailable',
                            ),
                            subtitle: context.tr(
                              'Dodirnite za pokušaj ponovo',
                              'Tap to try again',
                            ),
                            onTap: _retryMatches,
                          ),
                          _pickupStep(),
                        ],
                      );
                    }
                    final matches = snapshot.data ?? const <ReportMatch>[];
                    if (matches.isEmpty) {
                      return Column(
                        children: [
                          _TimelineStep(
                            icon: Icons.search,
                            title: context.tr(
                              'Nema mogućih poklapanja',
                              'No possible matches',
                            ),
                            subtitle: context.tr(
                              'Obavijestit ćemo vas o novim poklapanjima',
                              'We’ll notify you about new matches',
                            ),
                            current: !_report.isClosed,
                          ),
                          _pickupStep(),
                        ],
                      );
                    }
                    final best = matches.first;
                    final requests = [
                      for (final match in matches)
                        if (match.requestStatus != null) match,
                    ];
                    final requested = requests.firstOrNull;
                    final awaitsMe =
                        _report.isFound &&
                        requests.any((r) => r.requestStatus == 'PENDING');
                    return Column(
                      children: [
                        _TimelineStep(
                          icon: Icons.check,
                          title: context.tr(
                            '${matches.length} moguća poklapanja',
                            '${matches.length} possible matches',
                          ),
                          subtitle: [
                            if (best.score != null)
                              context.tr(
                                'Najbolje: ${(best.score! * 100).round()}%',
                                'Best: ${(best.score! * 100).round()}%',
                              ),
                            if (best.location?.isNotEmpty == true)
                              best.location!,
                          ].join(', '),
                          complete: true,
                          onTap: () => _showMatches(matches),
                        ),
                        if (requested != null)
                          _TimelineStep(
                            icon: Icons.check,
                            title: awaitsMe
                                ? context.tr(
                                    'Zahtjevi za preuzimanje: ${requests.length}',
                                    'Pickup requests: ${requests.length}',
                                  )
                                : '${_requestLabel(context, requested.requestStatus!)} · ${requested.reporter}',
                            subtitle: awaitsMe
                                ? context.tr(
                                    'Dodirnite da odgovorite',
                                    'Tap to answer',
                                  )
                                : _pickupStatus(
                                    context,
                                    requested.requestStatus,
                                  ),
                            current: !_report.isClosed,
                            complete: _report.isClosed,
                            onTap: () => _showMatches(requests),
                          ),
                        _pickupStep(),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
          if (!_report.isClosed)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
              child: Column(
                children: [
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isSubmitting ? null : _editReport,
                      icon: const Icon(Icons.edit_outlined),
                      label: const LocalizedText(
                        'Uredi prijavu',
                        'Edit report',
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: _isSubmitting ? null : _closeReport,
                      style: profileButtonStyle(
                        background: LostlyColors.graphite,
                        foreground: Colors.white,
                      ),
                      child: _isSubmitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const LocalizedText(
                              'Zatvori prijavu',
                              'Close report',
                            ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _isSubmitting ? null : _reportProblem,
                    icon: Icon(
                      Icons.shield_outlined,
                      color: Theme.of(context).colorScheme.error,
                    ),
                    label: LocalizedText(
                      'Prijavi problem',
                      'Report a problem',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

class _ReportDetailCard extends StatelessWidget {
  const _ReportDetailCard({required this.report});

  final ItemReport report;

  @override
  Widget build(BuildContext context) => ProfileSurface(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _TicketHole(),
              const SizedBox(width: 9),
              _ItemIcon(report: report, size: 76),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        _StatusTag(
                          label: report.isFound
                              ? context.tr('PRONAĐENO', 'FOUND')
                              : context.tr('IZGUBLJENO', 'LOST'),
                          color: report.isFound
                              ? LostlyColors.found
                              : LostlyColors.lost,
                        ),
                        _StatusTag(
                          label: report.isClosed
                              ? context.tr('Zatvorena', 'Closed')
                              : context.tr('Otvorena', 'Open'),
                          color: report.isClosed
                              ? const Color(0xFFE2E5E7)
                              : const Color(0xFFD8EEE7),
                          foreground: report.isClosed
                              ? LostlyColors.mutedText
                              : LostlyColors.found,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      report.title,
                      style: const TextStyle(
                        fontSize: 19,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (report.location case final location?
                        when location.isNotEmpty)
                      Row(
                        children: [
                          _StatusTag(
                            label: _locationCode(location),
                            color: profileDivider,
                            foreground: LostlyColors.graphite,
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              location,
                              style: TextStyle(
                                color: context.panelMuted,
                                fontSize: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
          if ((report.privateDetail ?? report.description) case final detail?
              when detail.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Icon(
                    report.privateDetail == null
                        ? Icons.description_outlined
                        : Icons.lock_outline,
                    size: 18,
                    color: context.panelMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      detail,
                      style: TextStyle(color: context.panelMuted, fontSize: 14),
                    ),
                  ),
                ],
              ),
            ),
          ],
          Divider(height: 24, color: context.panelOutline),
          Row(
            children: [
              Expanded(
                child: Text(
                  report.code,
                  style: TextStyle(
                    fontFamily: 'Barlow Condensed',
                    fontSize: 15,
                    letterSpacing: .8,
                    color: context.panelMuted,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Flexible(
                flex: 2,
                child: Text(
                  _incidentDateLabel(context, report),
                  textAlign: TextAlign.end,
                  style: TextStyle(color: context.panelMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _TimelineStep extends StatelessWidget {
  const _TimelineStep({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.complete = false,
    this.current = false,
    this.last = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool complete;
  final bool current;
  final bool last;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final markerColor = context.isDark
        ? LostlyColors.signal
        : LostlyColors.graphite;
    return InkWell(
      onTap: onTap,
      child: Stack(
        children: [
          if (!last)
            Positioned(
              left: 11,
              top: 23,
              bottom: 0,
              width: 2,
              child: ColoredBox(
                color: complete ? markerColor : context.panelOutline,
              ),
            ),
          Padding(
            padding: EdgeInsets.only(bottom: last ? 6 : 16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: complete
                        ? markerColor
                        : current
                        ? LostlyColors.signal
                        : context.pageCanvas,
                    border: complete
                        ? null
                        : Border.all(
                            color: current
                                ? LostlyColors.signalSoft
                                : context.panelOutline,
                            width: current ? 3 : 2,
                          ),
                  ),
                  child: complete
                      ? Icon(
                          icon,
                          size: 17,
                          color: context.isDark
                              ? LostlyColors.graphite
                              : LostlyColors.signal,
                        )
                      : null,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: complete || current
                              ? context.panelText
                              : context.panelMuted,
                        ),
                      ),
                      if (subtitle case final text?) ...[
                        const SizedBox(height: 2),
                        Text(text, style: TextStyle(color: context.panelMuted)),
                      ],
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(Icons.chevron_right, color: context.panelMuted),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportMatchesSheet extends StatelessWidget {
  const _ReportMatchesSheet({
    required this.matches,
    required this.onMessage,
    this.onAnswer,
    this.onClaim,
  });

  final List<ReportMatch> matches;
  final ValueChanged<ReportMatch> onMessage;
  final void Function(ReportMatch match, bool accept)? onAnswer;

  /// Set for the owner of a lost report, to ask for a found item.
  final ValueChanged<ReportMatch>? onClaim;

  @override
  Widget build(BuildContext context) => Container(
    height: MediaQuery.sizeOf(context).height * .72,
    decoration: BoxDecoration(
      color: context.panelColor,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    ),
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Row(
              children: [
                const Expanded(
                  child: LocalizedText(
                    'Moguća poklapanja',
                    'Possible matches',
                    style: TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontSize: 28,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              itemCount: matches.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final match = matches[index];
                final answer = onAnswer;
                final claim = onClaim;
                return _ReportMatchTile(
                  match: match,
                  onMessage: () => onMessage(match),
                  onAnswer: answer == null || match.requestStatus != 'PENDING'
                      ? null
                      : (accept) => answer(match, accept),
                  onClaim: claim == null || match.requestStatus != null
                      ? null
                      : () => claim(match),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class _ReportMatchTile extends StatelessWidget {
  const _ReportMatchTile({
    required this.match,
    required this.onMessage,
    this.onAnswer,
    this.onClaim,
  });

  final ReportMatch match;
  final VoidCallback onMessage;

  /// Set when the match has a pending request the viewer can answer.
  final ValueChanged<bool>? onAnswer;

  /// Set when the viewer can ask the finder for this item.
  final VoidCallback? onClaim;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(18),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _matchRow(context),
        if (match.requestStatus case final status?) ...[
          const SizedBox(height: 10),
          Text(
            onAnswer == null
                ? _pickupStatus(context, status)
                : context.tr(
                    '${match.reporter} traži predmet:',
                    '${match.reporter} is asking for the item:',
                  ),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (match.requestMessage?.isNotEmpty == true)
            Text(
              '„${match.requestMessage}“',
              style: TextStyle(color: context.panelMuted),
            ),
        ],
        if (onClaim case final claim?) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: claim,
              child: const LocalizedText('Ovo je moje', 'This is mine'),
            ),
          ),
        ],
        if (onAnswer case final answer?) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => answer(false),
                  child: const LocalizedText('Odbij', 'Decline'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  onPressed: () => answer(true),
                  child: const LocalizedText('Prihvati', 'Accept'),
                ),
              ),
            ],
          ),
        ],
      ],
    ),
  );

  Widget _matchRow(BuildContext context) => Row(
    children: [
      const Icon(Icons.link, size: 26),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              match.title,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              [
                match.reporter,
                if (match.location?.isNotEmpty == true) match.location!,
              ].join(' · '),
              style: TextStyle(color: context.panelMuted),
            ),
          ],
        ),
      ),
      if (match.score != null)
        Text(
          '${(match.score! * 100).round()}%',
          style: const TextStyle(
            color: LostlyColors.found,
            fontWeight: FontWeight.w800,
          ),
        ),
      IconButton(
        tooltip: 'Poruka',
        onPressed: onMessage,
        icon: const Icon(Icons.chat_bubble_outline),
      ),
    ],
  );
}

class _CloseReportSheet extends StatefulWidget {
  const _CloseReportSheet({required this.report, this.returnRecipient});

  final ItemReport report;
  final String? returnRecipient;

  @override
  State<_CloseReportSheet> createState() => _CloseReportSheetState();
}

class _CloseReportSheetState extends State<_CloseReportSheet> {
  String _reason = 'RETURNED_THROUGH_LOSTLY';

  @override
  Widget build(BuildContext context) => Container(
    height: MediaQuery.sizeOf(context).height * .82,
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
    decoration: BoxDecoration(
      color: context.panelColor,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    ),
    child: SafeArea(
      child: Column(
        children: [
          Container(
            width: 42,
            height: 5,
            decoration: BoxDecoration(
              color: const Color(0xFFBDC4C9),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          const SizedBox(height: 16),
          const Align(
            alignment: Alignment.centerLeft,
            child: LocalizedText(
              'Zatvori prijavu',
              'Close report',
              style: TextStyle(
                fontFamily: 'Barlow Condensed',
                fontSize: 30,
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.only(top: 12),
              children: [
                _ClosedPreview(report: widget.report, reason: _reason),
                const SizedBox(height: 14),
                const LocalizedText(
                  'Zašto zatvarate prijavu?',
                  'Why are you closing this report?',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                _CloseReasonOption(
                  value: 'RETURNED_THROUGH_LOSTLY',
                  selected: _reason,
                  title: widget.report.isFound
                      ? context.tr(
                          'Vratio/la sam predmet vlasniku',
                          'I returned the item to its owner',
                        )
                      : context.tr(
                          'Vraćen mi je preko Lostlyja',
                          'Returned through Lostly',
                        ),
                  subtitle:
                      !widget.report.isFound && widget.returnRecipient != null
                      ? '${widget.returnRecipient} dobija oznaku za vraćeni predmet'
                      : null,
                  onSelected: (value) => setState(() => _reason = value),
                ),
                if (!widget.report.isFound) ...[
                  _CloseReasonOption(
                    value: 'FOUND_MYSELF',
                    selected: _reason,
                    title: context.tr(
                      'Pronašao/la sam ga sam/a',
                      'I found it myself',
                    ),
                    onSelected: (value) => setState(() => _reason = value),
                  ),
                  _CloseReasonOption(
                    value: 'NO_LONGER_LOOKING',
                    selected: _reason,
                    title: context.tr('Više ga ne tražim', 'No longer looking'),
                    onSelected: (value) => setState(() => _reason = value),
                  ),
                ],
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: LocalizedText(
                    'Prijava ostaje u vašoj historiji s pečatom. Drugi je više neće vidjeti u pretrazi.',
                    'The closed report stays in your history and is removed from search.',
                    style: TextStyle(
                      color: LostlyColors.mutedText,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () => Navigator.pop(context, _reason),
              style: profileButtonStyle(
                background: LostlyColors.graphite,
                foreground: Colors.white,
              ),
              child: const LocalizedText('Zatvori prijavu', 'Close report'),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            style: TextButton.styleFrom(
              minimumSize: const Size.fromHeight(56),
              textStyle: const TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            child: const LocalizedText('Odustani', 'Cancel'),
          ),
        ],
      ),
    ),
  );
}

class _ClosedPreview extends StatelessWidget {
  const _ClosedPreview({required this.report, required this.reason});

  final ItemReport report;
  final String reason;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      border: Border.all(color: const Color(0xFFE0E4E6)),
      borderRadius: BorderRadius.circular(20),
    ),
    child: Stack(
      alignment: Alignment.centerRight,
      children: [
        Opacity(
          opacity: .62,
          child: Row(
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
                    _StatusTag(
                      label: report.isFound
                          ? context.tr('PRONAĐENO', 'FOUND')
                          : context.tr('IZGUBLJENO', 'LOST'),
                      color: report.isFound
                          ? LostlyColors.found
                          : LostlyColors.lost,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      report.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Transform.rotate(
          angle: -.15,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: .75),
              border: Border.all(color: LostlyColors.found, width: 3),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              switch (reason) {
                'RETURNED_THROUGH_LOSTLY' => context.tr('VRAĆENO', 'RETURNED'),
                'FOUND_MYSELF' => context.tr('PRONAĐENO', 'FOUND'),
                _ => context.tr('ZATVORENO', 'CLOSED'),
              },
              style: const TextStyle(
                color: LostlyColors.found,
                fontFamily: 'Barlow Condensed',
                fontSize: 21,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _CloseReasonOption extends StatelessWidget {
  const _CloseReasonOption({
    required this.value,
    required this.selected,
    required this.title,
    required this.onSelected,
    this.subtitle,
  });

  final String value;
  final String selected;
  final String title;
  final String? subtitle;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final isSelected = selected == value;
    return Semantics(
      selected: isSelected,
      child: InkWell(
        onTap: () => onSelected(value),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 56),
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: context.panelColor,
            border: Border.all(
              color: isSelected ? context.panelText : const Color(0xFFD9DEE1),
              width: isSelected ? 2 : 1,
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Icon(
                isSelected
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                size: 24,
                color: isSelected
                    ? LostlyColors.graphite
                    : LostlyColors.mutedText,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: isSelected
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                    ),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        subtitle!,
                        style: TextStyle(
                          color: context.panelMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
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

class _EditReportSheet extends StatefulWidget {
  const _EditReportSheet({required this.report, required this.apiService});

  final ItemReport report;
  final LostlyApiService apiService;

  @override
  State<_EditReportSheet> createState() => _EditReportSheetState();
}

class _EditReportSheetState extends State<_EditReportSheet> {
  late final _titleController = TextEditingController(
    text: widget.report.title,
  );
  late final _descriptionController = TextEditingController(
    text: widget.report.description ?? '',
  );
  late final _locationController = TextEditingController(
    text: widget.report.location ?? '',
  );
  late final _privateDetailController = TextEditingController(
    text: widget.report.privateDetail ?? '',
  );
  bool _submitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _locationController.dispose();
    _privateDetailController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final title = _titleController.text.trim();
    if (title.isEmpty || title.length > 180) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: LocalizedText(
            'Unesite naziv do 180 znakova.',
            'Enter a name of up to 180 characters.',
          ),
        ),
      );
      return;
    }
    final description = _descriptionController.text.trim();
    final location = _locationController.text.trim();
    final privateDetail = _privateDetailController.text.trim();
    setState(() => _submitting = true);
    try {
      await widget.apiService.updateReport(
        reportId: widget.report.id,
        title: title,
        description: description.isEmpty ? null : description,
        location: location.isEmpty ? null : location,
        privateDetail: privateDetail,
      );
      if (mounted) {
        Navigator.pop(
          context,
          widget.report.copyWith(
            title: title,
            description: description.isEmpty ? null : description,
            location: location.isEmpty ? null : location,
            privateDetail: privateDetail,
            clearDescription: description.isEmpty,
            clearLocation: location.isEmpty,
          ),
        );
      }
    } on LostlyApiException catch (error) {
      if (mounted) {
        context.showMessage(error.message);
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _BottomForm(
    title: context.tr('Uredi prijavu', 'Edit report'),
    fields: [
      TextField(
        controller: _titleController,
        maxLength: 180,
        decoration: InputDecoration(
          labelText: context.tr('Naziv predmeta', 'Item name'),
        ),
      ),
      TextField(
        controller: _descriptionController,
        maxLength: 5000,
        maxLines: 3,
        decoration: InputDecoration(
          labelText: context.tr('Opis', 'Description'),
        ),
      ),
      TextField(
        controller: _locationController,
        maxLength: 180,
        decoration: InputDecoration(
          labelText: context.tr('Lokacija', 'Location'),
        ),
      ),
      TextField(
        controller: _privateDetailController,
        maxLength: 500,
        maxLines: 2,
        decoration: InputDecoration(
          labelText: context.tr('Privatni detalj', 'Private detail'),
          prefixIcon: Icon(Icons.lock_outline),
        ),
      ),
    ],
    submitting: _submitting,
    onSave: _save,
  );
}

class _BottomForm extends StatelessWidget {
  const _BottomForm({
    required this.title,
    required this.fields,
    required this.submitting,
    required this.onSave,
  });

  final String title;
  final List<Widget> fields;
  final bool submitting;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      20 + MediaQuery.viewInsetsOf(context).bottom,
    ),
    decoration: BoxDecoration(
      color: context.panelColor,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
    ),
    child: SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Barlow Condensed',
                fontSize: 30,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 12),
            ...fields,
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: submitting ? null : onSave,
                child: submitting
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const LocalizedText('Sačuvaj', 'Save'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
