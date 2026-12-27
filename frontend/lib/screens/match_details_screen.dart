part of 'matches_screen.dart';

class MatchDetailsScreen extends StatefulWidget {
  const MatchDetailsScreen({
    super.key,
    required this.api,
    required this.matchId,
    this.initialMatch,
  });

  final LostlyApiService api;
  final String matchId;
  final MatchDetails? initialMatch;

  @override
  State<MatchDetailsScreen> createState() => _MatchDetailsScreenState();
}

class _MatchDetailsScreenState extends State<MatchDetailsScreen> {
  late Future<MatchDetails> _details = _loadDetails();
  bool _busy = false;

  Future<MatchDetails> _loadDetails() => widget.api.getMatchDetails(
    widget.matchId,
    initialMatch: widget.initialMatch,
  );

  Future<void> _openChat() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final chat = await widget.api.openChat(widget.matchId);
      if (!mounted) return;
      await context.open(ChatScreen(chat: chat, apiService: widget.api));
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _claim(MatchDetails match) async {
    final sent = await sendPickupRequest(
      context,
      widget.api,
      foundReportId: match.foundItem.id!,
      matchId: match.id,
    );
    if (sent && mounted) {
      setState(() {
        _details = _loadDetails();
      });
    }
  }

  Future<void> _dismiss() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.api.dismissMatch(widget.matchId);
      if (mounted) Navigator.of(context).pop(true);
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _answer(MatchDetails match, bool accept) async {
    if (_busy) return;
    setState(() => _busy = true);
    final answered = await answerPickupRequest(
      context,
      widget.api,
      reportId: match.foundItem.id!,
      matchId: match.id,
      accept: accept,
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      _details = _loadDetails();
    });
    if (answered && accept) await _openChat();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<MatchDetails>(
    future: _details,
    builder: (context, snapshot) => Scaffold(
      backgroundColor: context.pageCanvas,
      appBar: AppBar(
        leading: const BackButton(),
        title: const LocalizedText(
          'Moguće poklapanje',
          'Possible match',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          if (snapshot.data?.isFinder == false)
            PopupMenuButton<String>(
              enabled: !_busy,
              onSelected: (_) => _dismiss(),
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'dismiss',
                  child: LocalizedText('Nije moje, sakrij', 'Not mine, hide'),
                ),
              ],
            ),
        ],
      ),
      body: _body(snapshot),
    ),
  );

  Widget _body(AsyncSnapshot<MatchDetails> snapshot) {
    if (snapshot.connectionState != ConnectionState.done) {
      return const Center(child: CircularProgressIndicator());
    }
    if (snapshot.hasError || !snapshot.hasData) {
      return Center(
        child: TextButton(
          onPressed: () => setState(() {
            _details = _loadDetails();
          }),
          child: const LocalizedText(
            'Detalji nisu učitani. Pokušaj ponovo.',
            'Could not load match details. Try again.',
          ),
        ),
      );
    }
    final match = snapshot.requireData;
    final panels = <Widget>[
      _MatchConnection(match: match),
      if (match.isReportMatchSummary &&
          (match.candidate.reporter != null ||
              match.candidate.location != null))
        ProfileSurface(
          child: ListTile(
            leading: const Icon(Icons.person_outline),
            title: Text(match.candidate.reporter ?? match.candidate.location!),
            subtitle:
                match.candidate.reporter != null &&
                    match.candidate.location != null
                ? Text(match.candidate.location!)
                : null,
          ),
        ),
      if (match.isFinder &&
          match.candidate.description?.isNotEmpty == true) ...[
        ProfileSurface(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text(match.candidate.description!),
          ),
        ),
      ],
      if (match.requestStatus case final status?) ...[
        _RequestBanner(
          key: const ValueKey('match-request-banner'),
          status: status,
          isFinder: match.isFinder,
        ),
        if (match.isFinder && match.requestMessage?.isNotEmpty == true)
          ProfileSurface(
            key: const ValueKey('match-proof-card'),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  const LocalizedText(
                    'Dokaz vlasništva',
                    'Proof of ownership',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(match.requestMessage!),
                ],
              ),
            ),
          ),
      ] else if (match.isFinder) ...[
        const ProfileSurface(
          child: ListTile(
            leading: Icon(Icons.hourglass_top),
            title: LocalizedText('Čeka zahtjev', 'Awaiting request'),
          ),
        ),
      ],
      if (!match.isReportMatchSummary) _ReasonPanel(match: match),
      const _CautionBanner(),
    ];
    final actions = _actions(match);
    final textScale = MediaQuery.textScalerOf(context).scale(16);
    return LayoutBuilder(
      builder: (context, constraints) {
        // On short or large-text layouts, scroll the actions with the cards
        // so a tall button group cannot consume the available screen height.
        final scrollActions = constraints.maxHeight < 400 || textScale > 24;
        final items = [...panels, if (scrollActions) actions];
        final list = ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(height: 16),
          itemBuilder: (_, index) => items[index],
        );
        if (scrollActions) return SafeArea(top: false, child: list);
        return Column(
          children: [
            Expanded(child: list),
            DecoratedBox(
              decoration: BoxDecoration(
                color: context.pageCanvas,
                border: Border(top: BorderSide(color: context.panelOutline)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
                  child: actions,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _actions(MatchDetails match) {
    final request = match.requestStatus;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    final message = OutlinedButton.icon(
      onPressed: _busy ? null : _openChat,
      icon: const Icon(Icons.chat_bubble_outline),
      label: match.isFinder && request == 'ACCEPTED'
          ? const LocalizedText(
              'Dogovori preuzimanje',
              'Arrange pickup',
              textAlign: TextAlign.center,
            )
          : const LocalizedText(
              'Poruka',
              'Message',
              textAlign: TextAlign.center,
            ),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 52),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        foregroundColor: context.panelText,
        side: BorderSide(color: context.panelOutline),
        shape: shape,
      ),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (match.isFinder) ...[
          if (request == 'PENDING')
            PickupAnswerButtons(
              onAnswer: _busy ? null : (accept) => _answer(match, accept),
            ),
          message,
        ] else
          ResponsiveActionPair(
            minRowWidth: 310,
            secondary: message,
            primary: FilledButton(
              onPressed: _busy
                  ? null
                  : switch (request) {
                      null => () => _claim(match),
                      'ACCEPTED' => _openChat,
                      _ => null,
                    },
              style: FilledButton.styleFrom(
                backgroundColor: LostlyColors.signal,
                foregroundColor: LostlyColors.graphite,
                minimumSize: const Size(0, 52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 12,
                ),
                shape: shape,
              ),
              child: _busy
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(
                      pickupActionLabel(context, request),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
            ),
          ),
        if (request == null && !match.isFinder)
          TextButton(
            onPressed: _busy ? null : _dismiss,
            child: const LocalizedText(
              'Nije moje, sakrij',
              'Not mine, hide',
              textAlign: TextAlign.center,
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
      ],
    );
  }
}

class _MatchConnection extends StatelessWidget {
  const _MatchConnection({required this.match});

  final MatchDetails match;

  @override
  Widget build(BuildContext context) {
    final lost = _ConnectionItem(
      key: const ValueKey('match-lost-card'),
      report: match.lostItem,
      found: false,
      owned: !match.isFinder,
    );
    final found = _ConnectionItem(
      key: const ValueKey('match-found-card'),
      report: match.foundItem,
      found: true,
      owned: match.isFinder,
    );
    final score = _ScoreBlocks(percent: match.similarityPercent ?? 0);
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide =
            constraints.maxWidth >= MediaQuery.textScalerOf(context).scale(560);
        if (wide) {
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Expanded(child: lost),
                Center(child: score),
                Expanded(child: found),
              ],
            ),
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            lost,
            Row(
              spacing: 12,
              children: [
                Expanded(child: Divider(color: context.panelOutline)),
                score,
                Expanded(child: Divider(color: context.panelOutline)),
              ],
            ),
            found,
          ],
        );
      },
    );
  }
}

class _ConnectionItem extends StatelessWidget {
  const _ConnectionItem({
    super.key,
    required this.report,
    required this.found,
    required this.owned,
  });

  final MatchReport report;
  final bool found;
  final bool owned;

  @override
  Widget build(BuildContext context) => ProfileSurface(
    radius: 17,
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          _ItemGlyph(report: report),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TypeLabel(found: found),
                const SizedBox(height: 6),
                Text(
                  owned
                      ? context.tr(
                          'Vaš: ${report.title}',
                          'Yours: ${report.title}',
                        )
                      : report.title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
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

class _ReasonPanel extends StatelessWidget {
  const _ReasonPanel({required this.match});

  final MatchDetails match;

  @override
  Widget build(BuildContext context) => ProfileSurface(
    radius: 17,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      child: Column(
        children: [
          for (final (index, label) in [
            ('category', 'Kategorija', 'Category'),
            ('color', 'Boja', 'Color'),
            ('date', 'Datum', 'Date'),
            ('location', 'Lokacija', 'Location'),
            ('description', 'Opis', 'Description'),
            ('community', 'Zajednica', 'Community'),
            if (match.reasons.any((reason) => reason.criterion == 'event'))
              ('event', 'Događaj', 'Event'),
          ].indexed) ...[
            if (index > 0) Divider(height: 1, color: context.panelOutline),
            _ReasonRow(
              match: match,
              criterion: label.$1,
              bosnian: label.$2,
              english: label.$3,
            ),
          ],
        ],
      ),
    ),
  );
}

class _ReasonRow extends StatelessWidget {
  const _ReasonRow({
    required this.match,
    required this.criterion,
    required this.bosnian,
    required this.english,
  });

  final MatchDetails match;
  final String criterion;
  final String bosnian;
  final String english;

  @override
  Widget build(BuildContext context) {
    final reason = match.reasons
        .where((reason) => reason.criterion == criterion)
        .firstOrNull;
    final value = switch (criterion) {
      'category' => context.tr(
        reason?.matched == true ? 'Ista kategorija' : 'Kategorija različita',
        reason?.matched == true ? 'Same category' : 'Different category',
      ),
      'color' => _colors(context, match),
      'date' => _date(context, match, reason),
      'location' =>
        reason?.distanceMeters == null
            ? reason?.detail ?? context.tr('Nije dostupno', 'Unavailable')
            : context.tr(
                '${reason!.distanceMeters} m udaljeno',
                '${reason.distanceMeters} m away',
              ),
      'description' =>
        reason?.words.isNotEmpty == true
            ? '${reason!.words.length} ${context.tr('riječi', 'words')}: ${reason.words.take(3).join(', ')}'
            : reason?.detail ?? context.tr('Nema podudaranja', 'No overlap'),
      'community' => _community(match, reason, context),
      'event' =>
        reason?.matched == true
            ? match.foundItem.eventTitle ??
                  context.tr('Isti događaj', 'Same event')
            : context.tr('Nema zajedničkog događaja', 'No shared event'),
      _ => reason?.detail ?? '',
    };
    final partial =
        criterion == 'description' && reason?.words.isNotEmpty == true;
    final color = reason?.matched == true && !partial
        ? const Color(0xFF00876A)
        : partial
        ? const Color(0xFFAD7900)
        : context.panelMuted;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            reason?.matched == true && !partial
                ? Icons.check_circle_outline
                : partial
                ? Icons.radio_button_checked
                : Icons.circle_outlined,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 9),
          Expanded(
            child: LocalizedText(
              bosnian,
              english,
              style: TextStyle(fontSize: 12, color: context.panelText),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: 11, color: context.panelMuted),
            ),
          ),
        ],
      ),
    );
  }

  String _colors(BuildContext context, MatchDetails match) {
    final common = match.lostItem.colors
        .where(match.foundItem.colors.contains)
        .toList();
    if (common.isNotEmpty) {
      return common
          .map((value) {
            final color = LostlyColors.itemPalette
                .where((entry) => entry.$1 == value)
                .firstOrNull;
            return color == null ? value : context.tr(color.$2, color.$3);
          })
          .join(' i ');
    }
    final reason = match.reasons
        .where((reason) => reason.criterion == criterion)
        .firstOrNull;
    return reason?.detail ?? context.tr('Boja nije navedena', 'Not provided');
  }

  String _date(BuildContext context, MatchDetails match, MatchReason? reason) {
    final detail = reason?.detail ?? '';
    if (detail.isNotEmpty) return detail;
    final date = match.lostItem.occurredOn;
    return date ?? context.tr('Datum nije naveden', 'Date not provided');
  }

  String _community(
    MatchDetails match,
    MatchReason? reason,
    BuildContext context,
  ) {
    if (reason?.matched == true) {
      return match.foundItem.communityName ??
          match.foundItem.eventTitle ??
          context.tr('Ista zajednica', 'Same community');
    }
    return reason?.detail ??
        context.tr('Nije ista zajednica', 'Different community');
  }
}

/// Where the owner's pickup request stands and what happens next.
class _RequestBanner extends StatelessWidget {
  const _RequestBanner({
    super.key,
    required this.status,
    required this.isFinder,
  });

  final String status;
  final bool isFinder;

  @override
  Widget build(BuildContext context) {
    final (icon, bosnian, english) = switch ((status, isFinder)) {
      ('ACCEPTED', true) => (
        Icons.check_circle_outline,
        'Zahtjev prihvaćen. Dogovorite preuzimanje u porukama.',
        'Request accepted. Arrange the pickup in messages.',
      ),
      ('REJECTED', true) => (
        Icons.cancel_outlined,
        'Zahtjev odbijen.',
        'Request declined.',
      ),
      ('PENDING', true) => (
        Icons.hourglass_top,
        'Provjerite dokaz vlasništva i odgovorite na zahtjev.',
        'Review the proof of ownership and answer the request.',
      ),
      ('ACCEPTED', false) => (
        Icons.check_circle_outline,
        'Pronalazač je prihvatio zahtjev. Dogovorite preuzimanje u porukama.',
        'The finder accepted your request. Arrange the pickup in messages.',
      ),
      ('REJECTED', false) => (
        Icons.cancel_outlined,
        'Pronalazač nije potvrdio vlasništvo. Možete mu poslati poruku.',
        'The finder could not confirm ownership. You can still message them.',
      ),
      _ => (
        Icons.hourglass_top,
        'Zahtjev je poslan. Obavijestit ćemo vas kada pronalazač odgovori.',
        'Request sent. We will notify you when the finder answers.',
      ),
    };
    return ProfileSurface(
      radius: 14,
      child: ListTile(
        leading: Icon(icon),
        title: LocalizedText(bosnian, english),
      ),
    );
  }
}

class _CautionBanner extends StatelessWidget {
  const _CautionBanner();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
    decoration: BoxDecoration(
      color: LostlyColors.signalSoft,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const Icon(Icons.balance_outlined, size: 19, color: Color(0xFF6D5100)),
        const SizedBox(width: 9),
        Expanded(
          child: Text(
            context.tr(
              'Ovo je procjena, ne dokaz. Pronalazač provjerava vaš opis prije nego prihvati zahtjev.',
              'This is an estimate, not proof. The finder checks your description before accepting the request.',
            ),
            style: const TextStyle(
              color: Color(0xFF614B10),
              fontSize: 12,
              height: 1.35,
            ),
          ),
        ),
      ],
    ),
  );
}
