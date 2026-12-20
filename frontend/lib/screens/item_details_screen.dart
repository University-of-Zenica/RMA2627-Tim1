import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../app/language.dart';
import '../components/pickup_request.dart';
import '../components/profile_surface.dart';
import '../components/report_photo.dart';
import '../models/item_report.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'chat_screen.dart';
import 'incident_screen.dart';
import 'profile_screen.dart';
import 'report_item_screen.dart';
import '../app/messages.dart';

class ItemDetailsScreen extends StatefulWidget {
  const ItemDetailsScreen({
    super.key,
    required this.report,
    required this.api,
    this.fromProfile = false,
  });
  final bool fromProfile;
  final ItemReport report;
  final LostlyApiService api;

  @override
  State<ItemDetailsScreen> createState() => _ItemDetailsScreenState();
}

class _ItemDetailsScreenState extends State<ItemDetailsScreen> {
  late var details = widget.api.getReportDetails(widget.report.id);
  int page = 0;
  bool busy = false;

  /// Set after this screen sends a request, before details are reloaded.
  bool sentRequest = false;

  Future<void> _flagReport() async {
    final reason = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              title: Text(
                context.tr('Razlog prijave', 'Report reason'),
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
            for (final (key, bs, en) in const [
              (
                'PERSONAL_DATA',
                'Lični podaci na fotografiji',
                'Personal data in a photo',
              ),
              ('FAKE_REPORT', 'Lažna prijava', 'Fake report'),
              ('SPAM', 'Spam', 'Spam'),
              ('WRONG_CATEGORY', 'Pogrešna kategorija', 'Wrong category'),
              (
                'INAPPROPRIATE_CONTENT',
                'Neprimjeren sadržaj',
                'Inappropriate content',
              ),
              ('OTHER', 'Ostalo', 'Other'),
            ])
              ListTile(
                title: LocalizedText(bs, en),
                onTap: () => Navigator.pop(context, key),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await widget.api.flagReport(widget.report.id, reason);
      if (mounted) {
        context.showMessage(
          context.tr(
            'Prijava je poslana na pregled.',
            'Report submitted for review.',
          ),
        );
      }
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    }
  }

  Future<void> _manageReport() async {
    try {
      final mine = await widget.api.getMyReports();
      if (!mounted) return;
      final report = mine.where((r) => r.id == widget.report.id).firstOrNull;
      if (report == null) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) =>
              MyReportScreen(report: report, apiService: widget.api),
        ),
      );
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        Navigator.pop(context, true);
      }
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    }
  }

  Future<void> claim(String? match) async {
    if (match == null || !widget.report.isFound) return contact(match);
    setState(() => busy = true);
    final sent = await sendPickupRequest(
      context,
      widget.api,
      foundReportId: widget.report.id,
      matchId: match,
    );
    if (mounted) {
      setState(() {
        busy = false;
        sentRequest = sent || sentRequest;
      });
    }
  }

  Future<void> contact(String? match) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      if (match == null) {
        final create = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(context.tr('Povežite prijave', 'Connect reports')),
            content: Text(
              context.tr(
                'Razgovor se otvara kroz podudaranje. Želite li prijaviti svoj predmet?',
                'A conversation opens through a match. Would you like to report your item?',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const LocalizedText('Nazad', 'Back'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const LocalizedText('Prijavi predmet', 'Report an item'),
              ),
            ],
          ),
        );
        if (!mounted || create != true) return;
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ReportItemScreen(
              api: widget.api,
              initialFound: !widget.report.isFound,
            ),
          ),
        );
        if (mounted && ModalRoute.isCurrentOf(context) == true) {
          final updatedDetails = widget.api.getReportDetails(widget.report.id);
          setState(() {
            details = updatedDetails;
          });
        }
      } else {
        final chat = await widget.api.openChat(match);
        if (mounted) {
          await Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ChatScreen(chat: chat, apiService: widget.api),
            ),
          );
        }
      }
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.report;
    final scheme = Theme.of(context).colorScheme;
    final headerButton = IconButton.styleFrom(
      backgroundColor: scheme.surfaceContainer,
      foregroundColor: scheme.onSurface,
      minimumSize: const Size.square(48),
      shape: const CircleBorder(),
    );
    final date = r.createdAt.toLocal();
    final local = MaterialLocalizations.of(context);
    final stamp =
        '${DateUtils.isSameDay(date, DateTime.now()) ? context.tr("Danas", "Today") : local.formatShortDate(date)}, ${local.formatTimeOfDay(TimeOfDay.fromDateTime(date))}';
    return FutureBuilder<Map<String, dynamic>>(
      future: details,
      builder: (context, state) {
        final data = state.data;
        final photos =
            (data?['photos'] as List?)?.cast<String>() ??
            [if (r.photoUrl != null) r.photoUrl!];
        final match = data?['matchId'] as String?;
        final request = sentRequest
            ? 'PENDING'
            : data?['requestStatus'] as String?;
        return Scaffold(
          backgroundColor: context.pageCanvas,
          body: ListView(
            padding: EdgeInsets.zero,
            children: [
              ColoredBox(
                color: const Color(0xff292c30),
                child: Column(
                  children: [
                    SizedBox(
                      height: (MediaQuery.sizeOf(context).width * .78)
                          .clamp(230, 420)
                          .toDouble(),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          const DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [Color(0xff72767a), Color(0xff292c30)],
                              ),
                            ),
                          ),
                          if (photos.isEmpty)
                            _fallback(r.category)
                          else
                            PageView.builder(
                              itemCount: photos.length,
                              onPageChanged: (index) =>
                                  setState(() => page = index),
                              itemBuilder: (_, i) => ReportPhoto(
                                url: photos[i],
                                placeholder: _fallback(r.category),
                              ),
                            ),
                          SafeArea(
                            bottom: false,
                            child: Align(
                              alignment: Alignment.topCenter,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    IconButton.filledTonal(
                                      style: headerButton,
                                      onPressed: () => Navigator.pop(context),
                                      icon: const Icon(Icons.arrow_back),
                                      tooltip: local.backButtonTooltip,
                                    ),
                                    const Spacer(),
                                    Builder(
                                      builder: (buttonContext) =>
                                          IconButton.filledTonal(
                                            style: headerButton,
                                            tooltip: context.tr(
                                              'Podijeli prijavu',
                                              'Share report',
                                            ),
                                            icon: const Icon(
                                              Icons.share_outlined,
                                            ),
                                            onPressed: () async {
                                              final box =
                                                  buttonContext
                                                          .findRenderObject()
                                                      as RenderBox;
                                              try {
                                                await SharePlus.instance.share(
                                                  ShareParams(
                                                    text: [
                                                      r.title,
                                                      r.code,
                                                      ?r.location,
                                                    ].join(' · '),
                                                    sharePositionOrigin:
                                                        box.localToGlobal(
                                                          Offset.zero,
                                                        ) &
                                                        box.size,
                                                  ),
                                                );
                                              } catch (_) {
                                                if (context.mounted) {
                                                  context.showMessage(
                                                    context.tr(
                                                      'Prijavu nije moguće podijeliti.',
                                                      'Could not share the report.',
                                                    ),
                                                  );
                                                }
                                              }
                                            },
                                          ),
                                    ),
                                    const SizedBox(width: 6),
                                    PopupMenuButton<String>(
                                      style: headerButton,
                                      icon: const Icon(Icons.more_vert),
                                      tooltip: local.moreButtonTooltip,
                                      onSelected: (action) async {
                                        if (action == 'flag') {
                                          await _flagReport();
                                          return;
                                        }
                                        if (action == 'incident') {
                                          await reportProblem(
                                            context,
                                            widget.api,
                                            r,
                                          );
                                          return;
                                        }
                                        await Clipboard.setData(
                                          ClipboardData(text: r.code),
                                        );
                                        if (context.mounted) {
                                          context.showMessage(
                                            context.tr(
                                              'Šifra kopirana.',
                                              'Code copied.',
                                            ),
                                          );
                                        }
                                      },
                                      itemBuilder: (_) => [
                                        if (data != null &&
                                            !r.isClosed &&
                                            data['isMine'] != true &&
                                            !widget.fromProfile)
                                          const PopupMenuItem(
                                            value: 'flag',
                                            child: LocalizedText(
                                              'Prijavi objavu',
                                              'Flag post',
                                            ),
                                          ),
                                        if (data != null && !r.isClosed)
                                          const PopupMenuItem(
                                            value: 'incident',
                                            child: LocalizedText(
                                              'Prijavi problem',
                                              'Report a problem',
                                            ),
                                          ),
                                        PopupMenuItem(
                                          value: 'code',
                                          child: Text(
                                            context.tr(
                                              'Kopiraj šifru',
                                              'Copy report code',
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          if (photos.isNotEmpty)
                            Positioned(
                              right: 16,
                              bottom: 8,
                              child: Chip(
                                label: Text('${page + 1} / ${photos.length}'),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      height: 22,
                      decoration: BoxDecoration(
                        color: context.pageCanvas,
                        borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(28),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: r.isFound
                                ? LostlyColors.found
                                : LostlyColors.lost,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 4,
                            ),
                            child: Text(
                              r.isFound
                                  ? context.tr('PRONAĐENO', 'FOUND')
                                  : context.tr('IZGUBLJENO', 'LOST'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                        Text(stamp),
                        Text(
                          r.code,
                          style: TextStyle(color: context.panelMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      r.title,
                      style: const TextStyle(
                        fontFamily: 'Barlow Condensed',
                        fontWeight: FontWeight.w900,
                        fontSize: 34,
                      ),
                    ),
                    if (r.location != null)
                      Text(
                        r.location!,
                        style: TextStyle(
                          color: context.panelMuted,
                          fontSize: 17,
                        ),
                      ),
                    if (r.group != null)
                      Chip(
                        avatar: const Icon(Icons.groups_outlined),
                        label: Text(
                          context.tr(
                            'Objavljeno u ${r.group}',
                            'Posted in ${r.group}',
                          ),
                        ),
                      ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      children: [
                        Chip(label: Text(context.categoryLabel(r.category))),
                        for (final (key, bs, en, swatch)
                            in LostlyColors.itemPalette)
                          if ((data?['colors'] as List?)?.contains(key) == true)
                            Chip(
                              avatar: CircleAvatar(
                                backgroundColor: swatch,
                                radius: 7,
                              ),
                              label: Text(context.tr(bs, en)),
                            ),
                      ],
                    ),
                    if (r.description?.isNotEmpty == true)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          r.description!,
                          style: const TextStyle(height: 1.55, fontSize: 16),
                        ),
                      ),
                    if (data?['hasPrivateDetail'] == true)
                      ListTile(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        tileColor: scheme.surfaceContainerHighest,
                        leading: const Icon(Icons.visibility_off_outlined),
                        title: const LocalizedText(
                          'Neki detalji su skriveni radi provjere vlasništva.',
                          'Some details are hidden to verify ownership.',
                        ),
                      ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        child: Text(r.reporter.characters.take(1).toString()),
                      ),
                      title: Text(r.reporter),
                      subtitle: data == null
                          ? null
                          : Text(
                              context.tr(
                                'Član od ${data['memberSince']}.',
                                'Member since ${data['memberSince']}',
                              ),
                            ),
                      trailing: data == null
                          ? null
                          : Text(
                              context.tr(
                                '${data['returned']} vraćenih',
                                '${data['returned']} returned',
                              ),
                            ),
                    ),
                    if (state.hasError)
                      TextButton.icon(
                        onPressed: () => setState(() {
                          details = widget.api.getReportDetails(r.id);
                        }),
                        icon: const Icon(Icons.refresh),
                        label: const LocalizedText(
                          'Ponovo učitaj detalje',
                          'Reload details',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          bottomNavigationBar: widget.fromProfile
              ? null
              : data?['isMine'] == true
              ? SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: ElevatedButton(
                      onPressed: _manageReport,
                      child: Text(
                        context.tr('Upravljaj prijavom', 'Manage report'),
                      ),
                    ),
                  ),
                )
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 16,
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: data == null || busy
                                ? null
                                : () => contact(match),
                            child: const LocalizedText('Poruka', 'Message'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton(
                            onPressed: data == null || busy
                                ? null
                                : !r.isFound
                                ? () => contact(match)
                                : switch (request) {
                                    'ACCEPTED' => () => contact(match),
                                    null => () => claim(match),
                                    _ => null,
                                  },
                            child: Text(
                              r.isFound
                                  ? pickupActionLabel(context, request)
                                  : context.tr(
                                      'Pronašao/la sam',
                                      'I found this',
                                    ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _fallback(String category) => Center(
    child: Icon(
      switch (category) {
        'Ključevi' => Icons.key,
        'Telefoni i elektronika' => Icons.phone_iphone,
        'Novčanici i torbe' => Icons.account_balance_wallet_outlined,
        _ => Icons.inventory_2_outlined,
      },
      size: 90,
      color: Colors.white54,
    ),
  );
}
