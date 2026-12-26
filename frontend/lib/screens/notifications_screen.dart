import 'package:flutter/material.dart';

import '../app/language.dart';
import '../app/messages.dart';
import '../components/profile_surface.dart';
import '../models/lostly_notification.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'admin_moderation_screen.dart';
import 'chat_screen.dart';
import 'incident_receipt.dart';
import 'matches_screen.dart';
import 'profile_screen.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({
    super.key,
    required this.apiService,
    this.messagesOnly = false,
    this.open,
  });

  final LostlyApiService apiService;
  final bool messagesOnly;

  /// A tapped push notification, opened as soon as the inbox shows.
  final LostlyNotification? open;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  late Future<List<LostlyNotification>> _feed = widget.apiService
      .getNotifications();
  final _read = <String>{};
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (widget.open case final item?) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openNotification(item),
      );
    }
  }

  Future<void> _refresh() async {
    final next = widget.apiService.getNotifications();
    setState(() {
      _feed = next;
    });
    try {
      await next;
    } on LostlyApiException {
      // The FutureBuilder displays the retry action.
    }
  }

  Future<void> _markRead(List<LostlyNotification> items) async {
    await widget.apiService.markNotificationsRead([
      for (final item in items) item.id,
    ]);
    if (mounted) setState(() => _read.addAll(items.map((item) => item.id)));
  }

  bool _isUnread(LostlyNotification item) =>
      item.unread && !_read.contains(item.id);

  Future<void> _openNotification(LostlyNotification item) async {
    setState(() => _saving = true);
    try {
      if (item.id.isNotEmpty && _isUnread(item)) await _markRead([item]);
      if (!mounted) return;
      await _openTarget(item);
      if (mounted) await _refresh();
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Opens the screen the notification is about: the chat for a message,
  /// the match for an owner (where they can ask for the item) and the
  /// report with its requests for a finder.
  Future<void> _openTarget(LostlyNotification item) async {
    final api = widget.apiService;
    Future<void> open(Widget screen) =>
        Navigator.of(context)
            .push<void>(MaterialPageRoute(builder: (_) => screen));
    if (item.kind == 'incident') {
      return item.incidentId?.isNotEmpty == true
          ? openIncidentReceipt(context, api, item.incidentId!)
          : openSafetyReports(context, api);
    }
    if (item.conversationId case final id?) {
      final chat = (await api.getChats()).where((c) => c.id == id).firstOrNull;
      if (chat != null && mounted) {
        await open(ChatScreen(chat: chat, apiService: api));
      }
      return;
    }
    final reportId = item.reportId;
    if (reportId == null) return;
    final report = await api.getMyReport(reportId);
    if (report == null || !mounted) return;
    final matchId = item.matchId;
    if (matchId != null && !report.isFound && !report.isClosed) {
      return open(MatchDetailsScreen(api: api, matchId: matchId));
    }
    await open(
      MyReportScreen(
        report: report,
        apiService: api,
        showMatchesOnOpen: matchId != null && !report.isClosed,
      ),
    );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<LostlyNotification>>(
    future: _feed,
    builder: (context, snapshot) {
      final items = (snapshot.data ?? const <LostlyNotification>[]).where(
        (item) => !widget.messagesOnly || item.kind == 'message',
      );
      final unread = items.where(_isUnread).toList();
      final today = DateUtils.dateOnly(DateTime.now());
      final sections = {
        context.tr('Danas', 'Today'): items.where(
          (item) => DateUtils.isSameDay(item.createdAt.toLocal(), today),
        ),
        context.tr('Ranije', 'Earlier'): items.where(
          (item) => !DateUtils.isSameDay(item.createdAt.toLocal(), today),
        ),
      };
      return Scaffold(
        backgroundColor: context.pageCanvas,
        appBar: profileAppBar(
          widget.messagesOnly
              ? context.tr('Poruke', 'Messages')
              : context.tr('Obavijesti', 'Notifications'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton(
                onPressed: _saving || unread.isEmpty
                    ? null
                    : () async {
                        try {
                          await _markRead(unread);
                        } on LostlyApiException catch (error) {
                          if (context.mounted) {
                            context.showMessage(error.message);
                          }
                        }
                      },
                child: const LocalizedText(
                  'Označi sve',
                  'Mark all read',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              if (snapshot.hasError)
                Center(
                  child: TextButton(
                    onPressed: _refresh,
                    child: const LocalizedText(
                      'Obavijesti nisu učitane. Pokušaj ponovo.',
                      'Could not load notifications. Try again.',
                    ),
                  ),
                )
              else if (!snapshot.hasData)
                const Center(child: CircularProgressIndicator())
              else if (items.isEmpty)
                const Center(
                  child: LocalizedText(
                    'Nemate obavijesti.',
                    'You have no notifications.',
                  ),
                )
              else
                for (final section in sections.entries)
                  if (section.value.isNotEmpty) ...[
                    Text(
                      section.key,
                      style: TextStyle(
                        color: context.panelMuted,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 10),
                    ProfileSurface(
                      child: Column(
                        children: [
                          for (final (index, item)
                              in section.value.indexed) ...[
                            if (index > 0)
                              const Divider(
                                indent: 16,
                                height: 1,
                                color: profileDivider,
                              ),
                            _NotificationRow(
                              item: item,
                              unread: _isUnread(item),
                              today:
                                  section.key == context.tr('Danas', 'Today'),
                              onTap: _saving
                                  ? null
                                  : () => _openNotification(item),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),
                  ],
            ],
          ),
        ),
      );
    },
  );
}

class _NotificationRow extends StatelessWidget {
  const _NotificationRow({
    required this.item,
    required this.unread,
    required this.today,
    this.onTap,
  });

  final LostlyNotification item;
  final bool unread;
  final bool today;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (icon, background, foreground) = switch (item.kind) {
      'incident' => (
        Icons.shield_outlined,
        LostlyColors.lostSoft,
        const Color(0xFFA82C14),
      ),
      'warning' => (
        Icons.warning_amber,
        LostlyColors.signalSoft,
        LostlyColors.graphite,
      ),
      'match' => (Icons.join_inner, LostlyColors.signal, LostlyColors.graphite),
      'request' => (
        Icons.front_hand_outlined,
        LostlyColors.signalSoft,
        LostlyColors.graphite,
      ),
      'message' => (
        Icons.chat_bubble_outline,
        const Color(0xFFCCE1D4),
        const Color(0xFF1B4A33),
      ),
      'accepted' => (
        Icons.check_circle_outline,
        profileMint,
        const Color(0xFF085B47),
      ),
      'rejected' => (
        Icons.cancel_outlined,
        const Color(0xFFFBE1D9),
        const Color(0xFFA82A13),
      ),
      'nearby' => (
        Icons.near_me_outlined,
        profileMint,
        const Color(0xFF085B47),
      ),
      _ => (Icons.schedule, profileDivider, LostlyColors.graphite),
    };
    final date = item.createdAt.toLocal();
    final minutes = DateTime.now().difference(date).inMinutes;
    final time = !today
        ? context.tr(
            '${date.day}. ${date.month}.',
            MaterialLocalizations.of(context).formatShortDate(date),
          )
        : minutes < 1
        ? context.tr('Upravo sada', 'Just now')
        : minutes < 60
        ? context.tr('prije $minutes min', '$minutes min ago')
        : context.tr('prije ${minutes ~/ 60} h', '${minutes ~/ 60} hr ago');
    final title = switch (item.kind) {
      'incident' => context.tr(
        item.title,
        item.title == 'Potrebni su dodatni podaci.'
            ? 'Additional information requested.'
            : 'Safety report reviewed.',
      ),
      'warning' => context.tr(
        'Upozorenje administratora',
        'Administrator warning',
      ),
      'match' => context.tr(
        item.title,
        item.title.replaceFirst('Novo poklapanje', 'New match'),
      ),
      'request' => context.tr(item.title, 'New pickup request.'),
      'accepted' => context.tr(item.title, 'Request accepted.'),
      'rejected' => context.tr(item.title, 'Request declined.'),
      'nearby' => context.tr(item.title, 'New items nearby.'),
      'reminder' => context.tr(item.title, 'Report open for 30 days.'),
      _ => item.title,
    };
    final body = item.kind == 'warning'
        ? item.body
              .split(', ')
              .map((reason) => moderationReason(context, reason))
              .join(', ')
        : context.tr(item.body, switch (item.kind) {
            'message' => item.body.replaceFirst(
              'vam je poslao poruku:',
              'sent you a message:',
            ),
            'match' => item.body.replaceFirst(
              'za vašu prijavu',
              'for your report',
            ),
            'request' => item.body.replaceFirst(' traži ', ' is asking for '),
            'accepted' || 'rejected' =>
              item.body
                  .replaceFirst('za ', 'for ')
                  .replaceFirst(
                    'Dogovorite preuzimanje u porukama.',
                    'Arrange the pickup in messages.',
                  )
                  .replaceFirst(
                    'Pronalazač nije potvrdio vlasništvo.',
                    'The finder could not confirm ownership.',
                  ),
            'nearby' => item.body.replaceFirst(
              'novih prijava u vašem području',
              'new reports in your area',
            ),
            'reminder' => 'Is your report still active?',
            _ => item.body,
          });
    return Material(
      color: unread
          ? context.isDark
                ? Theme.of(context).colorScheme.secondaryContainer
                : const Color(0xFFFFFBEB)
          : context.panelColor,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: background,
                  borderRadius: BorderRadius.circular(
                    item.kind == 'message' ? 20 : 12,
                  ),
                ),
                alignment: Alignment.center,
                child: item.kind == 'message'
                    ? Text(
                        item.title.characters.first.toUpperCase(),
                        style: TextStyle(
                          color: foreground,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      )
                    : Icon(icon, color: foreground, size: 23),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        style: TextStyle(
                          color: unread
                              ? context.panelText
                              : context.panelMuted,
                          fontSize: 14,
                          height: 1.43,
                        ),
                        children: [
                          TextSpan(
                            text: title,
                            style: TextStyle(
                              color: context.panelText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextSpan(text: ' $body'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      time,
                      style: TextStyle(color: context.panelMuted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              if (unread) ...[
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Icon(
                    Icons.circle,
                    size: 8,
                    color: LostlyColors.lost,
                    semanticLabel: 'Nepročitano',
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
