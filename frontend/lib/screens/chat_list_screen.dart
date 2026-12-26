import '../app/language.dart';
import '../components/profile_surface.dart';

import 'dart:async';

import 'package:flutter/material.dart';

import '../components/lostly_chat_card.dart';
import '../models/chat_preview.dart';
import '../models/lostly_user.dart';
import '../navigation/lostly_navigation.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'chat_screen.dart';
import 'matches_screen.dart';
import '../app/messages.dart';

enum _Filter { all, unread, requests }

class ChatListScreen extends StatefulWidget {
  const ChatListScreen({
    super.key,
    required this.user,
    required this.apiService,
  });

  final LostlyUser user;
  final LostlyApiService apiService;

  @override
  State<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends State<ChatListScreen> {
  var _filter = _Filter.all;
  List<ChatPreview>? _chats;
  List<MatchDetails>? _requests;
  String? _requestError;
  bool _loadingRequests = false;
  String? _error;
  late final Timer _timer;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _load());
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final chats = await widget.apiService.getChats();
      if (!mounted) return;
      setState(() {
        _chats = chats;
        _error = null;
      });
    } on LostlyApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
    if (mounted && _filter == _Filter.requests) await _loadRequests();
  }

  Future<void> _loadRequests() async {
    if (_loadingRequests) return;
    _loadingRequests = true;
    try {
      final data = await widget.apiService.getMatches(requestsOnly: true);
      if (mounted) {
        setState(() {
          _requests = data.matches
              .where((match) => match.requestStatus == 'PENDING')
              .toList();
          _requestError = null;
        });
      }
    } on LostlyApiException catch (error) {
      if (mounted) setState(() => _requestError = error.message);
    } finally {
      _loadingRequests = false;
    }
  }

  Future<void> _openRequest(MatchDetails match) async {
    await context.open(
      MatchDetailsScreen(api: widget.apiService, matchId: match.id),
    );
    if (mounted) await _load();
  }

  void _showSoon(String feature) =>
      context.showMessage('$feature uskoro stiže.');

  @override
  Widget build(BuildContext context) {
    final all = _chats ?? const <ChatPreview>[];
    final unread = all.where((chat) => chat.unread > 0).length;
    final chats = _filter == _Filter.unread
        ? all.where((chat) => chat.unread > 0)
        : all;
    final requestConversations = {
      for (final match in _requests ?? const <MatchDetails>[])
        match.conversationId,
    };
    final remainingRequests = all.where(
      (chat) =>
          chat.status == PickupStatus.pending &&
          !requestConversations.contains(chat.id),
    );

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 20,
        title: LocalizedText(
          'Poruke',
          'Messages',
          style: Theme.of(context).textTheme.displaySmall,
        ),
        actions: [
          IconButton(
            tooltip: 'Pretraži poruke',
            onPressed: () => _showSoon('Pretraga poruka'),
            icon: const Icon(Icons.search),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        children: [
          Wrap(
            spacing: 8,
            children: [
              for (final (filter, label) in [
                (_Filter.all, 'Sve'),
                (_Filter.unread, 'Nepročitane $unread'),
                (_Filter.requests, 'Zahtjevi'),
              ])
                ChoiceChip(
                  label: Text(label),
                  selected: _filter == filter,
                  showCheckmark: false,
                  selectedColor: context.isDark
                      ? LostlyColors.signalSoft
                      : LostlyColors.graphite,
                  labelStyle: TextStyle(
                    color: _filter == filter
                        ? (context.isDark
                              ? LostlyColors.graphite
                              : Colors.white)
                        : context.panelText,
                  ),
                  onSelected: (_) {
                    setState(() => _filter = filter);
                    if (filter == _Filter.requests) _loadRequests();
                  },
                ),
            ],
          ),
          const SizedBox(height: 14),
          if (_filter == _Filter.requests) ...[
            if (_requests == null && _requestError == null)
              const Center(child: CircularProgressIndicator()),
            if (_requestError != null)
              TextButton(onPressed: _loadRequests, child: Text(_requestError!)),
            if (_requests?.isEmpty == true && remainingRequests.isEmpty)
              const Center(
                child: LocalizedText('Nema zahtjeva.', 'No requests.'),
              ),
            for (final chat in remainingRequests)
              ProfileSurface(
                child: LostlyChatCard(
                  chat: chat,
                  onTap: () => context.open(
                    ChatScreen(chat: chat, apiService: widget.apiService),
                  ),
                ),
              ),
            for (final match in _requests ?? const <MatchDetails>[])
              ProfileSurface(
                child: ListTile(
                  leading: Icon(
                    match.isFinder ? Icons.call_received : Icons.call_made,
                  ),
                  title: Text(match.candidate.title),
                  subtitle: Text(
                    context.tr(
                      match.isFinder
                          ? 'Zahtjev za: ${match.ownedReport.title}'
                          : 'Poslan zahtjev',
                      match.isFinder
                          ? 'Request for: ${match.ownedReport.title}'
                          : 'Request sent',
                    ),
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _openRequest(match),
                ),
              ),
          ] else if (_chats == null)
            Center(
              child: _error == null
                  ? const CircularProgressIndicator()
                  : Text(_error!),
            )
          else if (chats.isEmpty)
            const Center(
              child: LocalizedText('Nema razgovora.', 'No conversations.'),
            )
          else
            Material(
              color: context.panelColor,
              borderRadius: BorderRadius.circular(18),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final chat in chats)
                    LostlyChatCard(
                      chat: chat,
                      onTap: () => context.open(
                        ChatScreen(chat: chat, apiService: widget.apiService),
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              const Icon(
                Icons.lock_outline,
                size: 16,
                color: LostlyColors.mutedText,
              ),
              const SizedBox(width: 8),
              Text(
                'Poruke vide samo učesnici razgovora.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ],
      ),
      bottomNavigationBar: LostlyNavigation(
        apiService: widget.apiService,
        selectedIndex: 3,
        user: widget.user,
      ),
    );
  }
}
