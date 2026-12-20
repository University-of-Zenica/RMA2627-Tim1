import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../app/language.dart';
import '../components/community_layout.dart';
import '../components/profile_surface.dart';
import '../models/community.dart';
import '../models/lostly_user.dart';
import '../navigation/lostly_navigation.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'community_create_screen.dart';
import 'community_detail_screen.dart';
import 'community_join_screen.dart';
import '../app/messages.dart';

class CommunitiesScreen extends StatefulWidget {
  const CommunitiesScreen({super.key, required this.user, required this.api});

  final LostlyUser user;
  final LostlyApiService api;

  @override
  State<CommunitiesScreen> createState() => _CommunitiesScreenState();
}

class _CommunitiesScreenState extends State<CommunitiesScreen> {
  var _discover = false;
  var _loading = true;
  var _loadGeneration = 0;
  int? _myCount;
  String? _joiningId;
  String? _error;
  List<CommunitySummary> _communities = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final communities = _discover
          ? await widget.api.discoverCommunities()
          : await widget.api.getMyCommunities();
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _communities = communities;
        if (!_discover) _myCount = communities.length;
        _loading = false;
      });
    } on LostlyApiException {
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _error = context.tr(
          'Zajednice se nisu učitale. Pokušajte ponovo.',
          'Could not load communities. Try again.',
        );
        _loading = false;
      });
    }
  }

  Future<void> _openCommunity(String communityId) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CommunityDetailScreen(
          communityId: communityId,
          api: widget.api,
          user: widget.user,
        ),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _joinPublic(CommunitySummary community) async {
    if (_joiningId != null) return;
    setState(() => _joiningId = community.id);
    try {
      await widget.api.joinCommunity(communityId: community.id);
      if (!mounted) return;
      setState(() => _discover = false);
      await _openCommunity(community.id);
    } on LostlyApiException {
      if (mounted) {
        _message(
          context.tr(
            'Pridruživanje nije uspjelo. Pokušajte ponovo.',
            'Could not join the community. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _joiningId = null);
    }
  }

  Future<void> _openJoin() async {
    final communityId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => CommunityJoinScreen(api: widget.api),
      ),
    );
    if (!mounted || communityId == null) return;
    setState(() => _discover = false);
    await _openCommunity(communityId);
  }

  Future<void> _create() async {
    final result = await Navigator.of(context).push<CommunityCreationResult>(
      MaterialPageRoute<CommunityCreationResult>(
        builder: (_) => CommunityCreateScreen(api: widget.api),
      ),
    );
    if (!mounted || result == null) return;
    setState(() => _discover = false);
    await _load();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CommunityDetailScreen(
          communityId: result.details.community.id,
          api: widget.api,
          user: widget.user,
          initialDetails: result.details,
          createdInvite: result.invite,
        ),
      ),
    );
    if (mounted) _load();
  }

  void _message(String message) => context.showMessage(message);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    body: SafeArea(
      bottom: false,
      child: CommunityContent(
        maxWidth: 720,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr('Zajednice', 'Communities'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.displaySmall
                          ?.copyWith(fontSize: 32, height: 1.1),
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filledTonal(
                    tooltip: context.tr(
                      'Unesi kod ili skeniraj QR',
                      'Enter code or scan QR',
                    ),
                    onPressed: _openJoin,
                    icon: const Icon(Icons.qr_code_2_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: CommunityTabs(
                labels: [
                  _myCount == null
                      ? context.tr('Moje', 'Mine')
                      : context.tr('Moje $_myCount', 'Mine $_myCount'),
                  context.tr('Otkrij', 'Discover'),
                ],
                selected: _discover ? 1 : 0,
                onChanged: (index) {
                  final value = index == 1;
                  if (_discover == value) return;
                  setState(() {
                    _discover = value;
                    _loading = true;
                  });
                  _load();
                },
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(_error!, textAlign: TextAlign.center),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _load,
                            child: Text(
                              context.tr('Pokušaj ponovo', 'Try again'),
                            ),
                          ),
                        ],
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: _communities.isEmpty
                          ? ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                48,
                                16,
                                24,
                              ),
                              children: [
                                Icon(
                                  _discover
                                      ? Icons.explore_outlined
                                      : Icons.groups_outlined,
                                  size: 54,
                                  color: context.panelMuted,
                                ),
                                const SizedBox(height: 12),
                                Center(
                                  child: Text(
                                    _discover
                                        ? context.tr(
                                            'Nema novih javnih zajednica.',
                                            'No new public communities.',
                                          )
                                        : context.tr(
                                            'Još niste član nijedne zajednice.',
                                            'You have not joined a community yet.',
                                          ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ],
                            )
                          : ListView.separated(
                              physics: const AlwaysScrollableScrollPhysics(),
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              itemCount: _communities.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                final community = _communities[index];
                                return CommunityPassCard(
                                  community: community,
                                  discover: _discover,
                                  onTap: () => _openCommunity(community.id),
                                  onJoin: _discover && _joiningId == null
                                      ? () => _joinPublic(community)
                                      : null,
                                );
                              },
                            ),
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.icon(
                  onPressed: _create,
                  style: profileButtonStyle(background: LostlyColors.signal),
                  icon: const Icon(Icons.add),
                  label: Text(context.tr('Nova zajednica', 'New community')),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
    bottomNavigationBar: LostlyNavigation(
      apiService: widget.api,
      selectedIndex: 2,
      user: widget.user,
    ),
  );
}

class CommunityPassCard extends StatelessWidget {
  const CommunityPassCard({
    super.key,
    required this.community,
    required this.onTap,
    this.discover = false,
    this.onJoin,
  });

  final CommunitySummary community;
  final VoidCallback onTap;
  final bool discover;
  final VoidCallback? onJoin;

  @override
  Widget build(BuildContext context) => ProfileSurface(
    radius: 18,
    child: InkWell(
      onTap: onTap,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                CommunityCategoryIcon(category: community.category, size: 54),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _CommunityTag(
                            icon: communityCategoryIcon(community.category),
                            label: communityCategoryName(
                              context,
                              community.category,
                            ),
                            color: const Color(0xFFDCE7FF),
                            ink: LostlyColors.info,
                          ),
                          _CommunityTag(
                            icon: community.isPrivate
                                ? Icons.lock_outline
                                : Icons.public,
                            label: community.isPrivate
                                ? context.tr('Privatna', 'Private')
                                : context.tr('Javna', 'Public'),
                            color: context.isDark
                                ? Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHigh
                                : const Color(0xFFE8EAEC),
                            ink: context.panelMuted,
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        community.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${community.memberCount} ${context.tr('članova', 'members')}',
                        style: TextStyle(
                          color: context.panelMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            indent: 14,
            endIndent: 14,
            color: context.panelOutline,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 14, 12),
            child: SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    community.code,
                    style: TextStyle(
                      color: context.panelMuted,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1,
                    ),
                  ),
                  if (discover)
                    TextButton(
                      onPressed: onJoin,
                      child: Text(context.tr('Pridruži se', 'Join')),
                    )
                  else ...[
                    if (community.matchCount > 0)
                      _CommunityTag(
                        icon: Icons.join_inner,
                        label: '${community.matchCount}',
                        color: LostlyColors.signalSoft,
                        ink: LostlyColors.graphite,
                      ),
                    Text(
                      '${community.activeItemCount} ${context.tr('aktivnih', 'active')}',
                      style: TextStyle(color: context.panelMuted, fontSize: 12),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _CommunityTag extends StatelessWidget {
  const _CommunityTag({
    required this.icon,
    required this.label,
    required this.color,
    required this.ink,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color ink;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 13, color: ink),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: TextStyle(
              color: ink,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    ),
  );
}

Future<void> showCommunityInviteSheet(
  BuildContext context, {
  required LostlyApiService api,
  required CommunitySummary community,
  required CommunityInvite invite,
  required bool isAdmin,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  constraints: const BoxConstraints(maxWidth: 560),
  showDragHandle: true,
  backgroundColor: context.panelColor,
  builder: (_) => _CommunityInviteSheet(
    api: api,
    community: community,
    invite: invite,
    isAdmin: isAdmin,
  ),
);

class _CommunityInviteSheet extends StatefulWidget {
  const _CommunityInviteSheet({
    required this.api,
    required this.community,
    required this.invite,
    required this.isAdmin,
  });

  final LostlyApiService api;
  final CommunitySummary community;
  final CommunityInvite invite;
  final bool isAdmin;

  @override
  State<_CommunityInviteSheet> createState() => _CommunityInviteSheetState();
}

class _CommunityInviteSheetState extends State<_CommunityInviteSheet> {
  late CommunityInvite _invite = widget.invite;
  var _busy = false;

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _invite.url));
    if (mounted) {
      context.showMessage(context.tr('Link kopiran.', 'Link copied.'));
    }
  }

  Future<void> _share({String? subject}) async {
    final renderBox = context.findRenderObject() as RenderBox?;
    await SharePlus.instance.share(
      ShareParams(
        title: widget.community.name,
        subject: subject,
        sharePositionOrigin: renderBox == null || !renderBox.hasSize
            ? null
            : renderBox.localToGlobal(Offset.zero) & renderBox.size,
        text:
            '${widget.community.name}\n${_invite.url}\n${context.tr('Kod', 'Code')}: ${_invite.inviteCode}',
      ),
    );
  }

  Future<void> _regenerate() async {
    setState(() => _busy = true);
    try {
      final invite = await widget.api.regenerateCommunityInvite(
        widget.community.id,
      );
      if (mounted) setState(() => _invite = invite);
    } on LostlyApiException {
      if (mounted) {
        context.showMessage(
          context.tr(
            'Novi kod nije kreiran. Pokušajte ponovo.',
            'Could not generate a new code. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final date = MaterialLocalizations.of(context)
        .formatShortDate(_invite.expiresAt.toLocal());
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.tr('Pozovi članove', 'Invite members'),
                    style: const TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: context.isDark
                    ? Theme.of(context).colorScheme.surfaceContainerHigh
                    : const Color(0xFFF4F5F6),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text(
                    context.tr('Kod za pridruživanje', 'Join code'),
                    style: TextStyle(
                      color: context.panelMuted,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final char in _invite.inviteCode.characters)
                        Container(
                          width: 30,
                          height: 38,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: LostlyColors.graphite,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            char,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr(
                      'Važi do $date. Možete ga poništiti u svakom trenutku.',
                      'Valid until $date. You can revoke it at any time.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: context.panelMuted, fontSize: 12),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.isDark
                          ? Theme.of(context).colorScheme.surfaceContainerHigh
                          : const Color(0xFFF4F5F6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _invite.url.replaceFirst('https://', ''),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _copy,
                  icon: const Icon(Icons.copy, size: 18),
                  label: Text(context.tr('Kopiraj', 'Copy')),
                  style: FilledButton.styleFrom(
                    backgroundColor: LostlyColors.graphite,
                    foregroundColor: Colors.white,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _InviteAction(
                  icon: Icons.chat_bubble_outline,
                  label: context.tr('Poruka', 'Message'),
                  onTap: () => _share(),
                ),
                _InviteAction(
                  icon: Icons.mail_outline,
                  label: context.tr('Email', 'Email'),
                  onTap: () => _share(subject: widget.community.name),
                ),
                _InviteAction(
                  icon: Icons.qr_code_2,
                  label: context.tr('QR kod', 'QR code'),
                  onTap: () => _showInviteQr(context, _invite.url),
                ),
                _InviteAction(
                  icon: Icons.more_horiz,
                  label: context.tr('Ostalo', 'More'),
                  onTap: () => _share(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              context.tr(
                'Svako ko ima kod može se pridružiti. Pozivajte samo ljude kojima vjerujete.',
                'Anyone with the code can join. Share it with people you trust.',
              ),
              style: TextStyle(color: context.panelMuted),
            ),
            if (widget.isAdmin) ...[
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: _busy ? null : _regenerate,
                icon: _busy
                    ? const SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
                label: Text(
                  context.tr('Napravi novi kod', 'Generate a new code'),
                ),
              ),
            ],
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () => _share(),
              style: profileButtonStyle(background: LostlyColors.signal),
              icon: const Icon(Icons.share_outlined),
              label: Text(context.tr('Podijeli link', 'Share link')),
            ),
          ],
        ),
      ),
    );
  }
}

class _InviteAction extends StatelessWidget {
  const _InviteAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            CircleAvatar(
              backgroundColor: context.isDark
                  ? Theme.of(context).colorScheme.surfaceContainerHigh
                  : const Color(0xFFECEFF0),
              foregroundColor: context.panelText,
              child: Icon(icon, size: 20),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _showInviteQr(BuildContext context, String url) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'QR kod za pridruživanje',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),
              QrImageView(data: url, size: 220),
              const SizedBox(height: 16),
              SelectableText(url),
            ],
          ),
        ),
      ),
    );
