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
        title: const LocalizedText('Moguće poklapanje', 'Possible match'),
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
    final request = match.requestStatus;
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 18),
            children: [
              _MatchConnection(match: match),
              const SizedBox(height: 12),
              if (match.isReportMatchSummary &&
                  (match.candidate.reporter != null ||
                      match.candidate.location != null))
                ProfileSurface(
                  child: ListTile(
                    leading: const Icon(Icons.person_outline),
                    title: Text(
                      match.candidate.reporter ?? match.candidate.location!,
                    ),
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
                    padding: const EdgeInsets.all(14),
                    child: Text(match.candidate.description!),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (match.requestStatus case final status?) ...[
                _RequestBanner(status: status, isFinder: match.isFinder),
                if (match.isFinder && match.requestMessage?.isNotEmpty == true)
                  ProfileSurface(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const LocalizedText(
                            'Dokaz vlasništva',
                            'Proof of ownership',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 6),
                          Text(match.requestMessage!),
                        ],
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
              ] else if (match.isFinder) ...[
                const ProfileSurface(
                  child: ListTile(
                    leading: Icon(Icons.hourglass_top),
                    title: LocalizedText('Čeka zahtjev', 'Awaiting request'),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (!match.isReportMatchSummary) ...[
                _ReasonPanel(match: match),
                const SizedBox(height: 12),
              ],
              const _CautionBanner(),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 5),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (match.isFinder) ...[
                  if (request == 'PENDING')
                    PickupAnswerButtons(
                      onAnswer: _busy
                          ? null
                          : (accept) => _answer(match, accept),
                    ),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _busy ? null : _openChat,
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: request == 'ACCEPTED'
                          ? const LocalizedText(
                              'Dogovori preuzimanje',
                              'Arrange pickup',
                            )
                          : const LocalizedText('Poruka', 'Message'),
                    ),
                  ),
                ] else
                  Row(
                    children: [
                      // Sized to its label, so it never wraps.
                      OutlinedButton.icon(
                        onPressed: _busy ? null : _openChat,
                        icon: const Icon(Icons.chat_bubble_outline),
                        label: const LocalizedText('Poruka', 'Message'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 50),
                          foregroundColor: context.panelText,
                          side: BorderSide(color: context.panelOutline),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: FilledButton(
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
                            minimumSize: const Size.fromHeight(50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _busy
                              ? const SizedBox.square(
                                  dimension: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : Text(
                                  pickupActionLabel(context, request),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                        ),
                      ),
                    ],
                  ),
                if (request == null && !match.isFinder)
                  TextButton(
                    onPressed: _busy ? null : _dismiss,
                    child: const LocalizedText(
                      'Nije moje, sakrij',
                      'Not mine, hide',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
              ],
            ),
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
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => SizedBox(
      height: 180,
      child: Stack(
        children: [
          Positioned.fill(
            child: CustomPaint(
              painter: _ConnectionPainter(
                color: context.panelText,
                dark: context.isDark,
              ),
            ),
          ),
          Positioned(
            left: 0,
            top: 8,
            width: math.min(constraints.maxWidth * .64, 360),
            child: _ConnectionItem(
              report: match.lostItem,
              found: false,
              owned: !match.isFinder,
            ),
          ),
          Positioned(
            right: 2,
            top: 20,
            child: _ScoreBlocks(percent: match.similarityPercent ?? 0),
          ),
          Positioned(
            right: 0,
            bottom: 8,
            width: math.min(constraints.maxWidth * .64, 360),
            child: _ConnectionItem(
              report: match.foundItem,
              found: true,
              owned: match.isFinder,
            ),
          ),
        ],
      ),
    ),
  );
}

class _ConnectionItem extends StatelessWidget {
  const _ConnectionItem({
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
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          _ItemGlyph(report: report),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _TypeLabel(found: found),
                const SizedBox(height: 4),
                Text(
                  owned
                      ? context.tr(
                          'Vaš: ${report.title}',
                          'Yours: ${report.title}',
                        )
                      : report.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12,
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

class _ConnectionPainter extends CustomPainter {
  const _ConnectionPainter({required this.color, required this.dark});

  final Color color;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..style = PaintingStyle.stroke;
    final path = Path()
      ..moveTo(12, 35)
      ..cubicTo(
        10,
        size.height - 2,
        size.width * .35,
        size.height,
        size.width * .48,
        size.height * .68,
      );
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_ConnectionPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.dark != dark;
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
    return SizedBox(
      height: 36,
      child: Row(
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
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
  const _RequestBanner({required this.status, required this.isFinder});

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
