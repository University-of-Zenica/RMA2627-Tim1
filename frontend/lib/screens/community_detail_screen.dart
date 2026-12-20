import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app/language.dart';
import '../components/community_layout.dart';
import '../components/report_photo.dart';
import '../components/profile_surface.dart';
import '../models/community.dart';
import '../models/lostly_user.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'communities_screen.dart';
import 'matches_screen.dart';
import 'report_item_screen.dart';
import '../app/messages.dart';

class CommunityDetailScreen extends StatefulWidget {
  const CommunityDetailScreen({
    super.key,
    required this.communityId,
    required this.api,
    required this.user,
    this.initialDetails,
    this.createdInvite,
  });

  final String communityId;
  final LostlyApiService api;
  final LostlyUser user;
  final CommunityDetails? initialDetails;
  final CommunityInvite? createdInvite;

  @override
  State<CommunityDetailScreen> createState() => _CommunityDetailScreenState();
}

class _CommunityDetailScreenState extends State<CommunityDetailScreen> {
  CommunityDetails? _details;
  CommunityInvite? _invite;
  String? _error;
  var _loading = true;
  var _tab = 0;
  var _changingMembership = false;

  @override
  void initState() {
    super.initState();
    _details = widget.initialDetails;
    _invite = widget.createdInvite ?? widget.initialDetails?.invite;
    if (_details == null) {
      _load();
    } else {
      _loading = false;
    }
    if (widget.createdInvite != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openInvite();
      });
    }
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final details = await widget.api.getCommunityDetails(widget.communityId);
      if (!mounted) return;
      setState(() {
        _details = details;
        _invite = details.invite;
        _loading = false;
      });
    } on LostlyApiException {
      if (!mounted) return;
      setState(() {
        _error = context.tr(
          'Zajednica nije dostupna.',
          'Community unavailable.',
        );
        _loading = false;
      });
    }
  }

  String? get _membershipRole {
    final details = _details;
    if (details == null) return null;
    if (details.community.membershipRole case final role?) return role;
    for (final member in details.members) {
      if (member.id == widget.user.id) return member.role;
    }
    return null;
  }

  bool get _isAdmin => _membershipRole == 'admin';
  bool get _isMember => _membershipRole != null;

  Future<void> _changeMembership({required bool leave}) async {
    if (_changingMembership) return;
    setState(() => _changingMembership = true);
    try {
      if (leave) {
        await widget.api.leaveCommunity(widget.communityId);
        if (mounted) Navigator.pop(context);
      } else {
        await widget.api.joinCommunity(communityId: widget.communityId);
        if (mounted) await _load();
      }
    } on LostlyApiException {
      if (mounted) {
        _message(
          context.tr(
            'Promjena članstva nije uspjela. Pokušajte ponovo.',
            'Could not change membership. Try again.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _changingMembership = false);
    }
  }

  Future<void> _openMatches(List<CommunityMatch> matches) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final match in matches)
              ListTile(
                leading: const Icon(Icons.join_inner),
                title: Text(match.lostTitle),
                subtitle: Text(match.foundTitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        MatchDetailsScreen(api: widget.api, matchId: match.id),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _openInvite() async {
    final community = _details?.community;
    if (community == null) return;
    var invite = _invite;
    if (invite == null && _isAdmin) {
      try {
        invite = await widget.api.regenerateCommunityInvite(community.id);
        _invite = invite;
      } on LostlyApiException {
        if (mounted) {
          _message(
            context.tr(
              'Poziv nije dostupan. Pokušajte ponovo.',
              'Invitation unavailable. Try again.',
            ),
          );
        }
        return;
      }
    }
    if (!mounted) return;
    if (invite == null) {
      _message(
        context.tr(
          'Samo administrator može pozivati članove.',
          'Only an admin can invite members.',
        ),
      );
      return;
    }
    await showCommunityInviteSheet(
      context,
      api: widget.api,
      community: community,
      invite: invite,
      isAdmin: _isAdmin,
    );
    if (mounted) _load();
  }

  Future<void> _openEvent(CommunitySummary community) async {
    final event = community.activeEvent;
    if (event == null) return;
    try {
      final fullEvent = await widget.api.getCommunityEvent(event.id);
      if (!mounted) return;
      final showItems = await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => CommunityLiveEventScreen(
            community: community,
            event: fullEvent,
            api: widget.api,
            canReport: _isMember,
          ),
        ),
      );
      if (showItems == true && mounted) setState(() => _tab = 0);
      if (mounted) _load();
    } on LostlyApiException {
      if (mounted) {
        _message(
          context.tr(
            'Događaj nije dostupan. Pokušajte ponovo.',
            'Event unavailable. Try again.',
          ),
        );
      }
    }
  }

  Future<void> _createEvent() async {
    final title = TextEditingController();
    final now = DateTime.now();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Novi događaj', 'New event')),
        content: TextField(
          controller: title,
          autofocus: true,
          decoration: InputDecoration(
            labelText: context.tr('Naziv događaja', 'Event name'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Odustani', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Kreiraj', 'Create')),
          ),
        ],
      ),
    );
    if (confirmed != true || title.text.trim().isEmpty || !mounted) {
      title.dispose();
      return;
    }
    final center = widget.api.searchLocation ?? const LatLng(43.8566, 18.3976);
    try {
      await widget.api.createCommunityEvent(widget.communityId, {
        'title': title.text.trim(),
        'latitude': center.latitude,
        'longitude': center.longitude,
        'radiusMeters': 400,
        'startsAt': now.toUtc().toIso8601String(),
        'endsAt': now.add(const Duration(days: 1)).toUtc().toIso8601String(),
      });
      if (mounted) await _load();
    } on LostlyApiException {
      if (mounted) {
        _message(
          context.tr(
            'Događaj nije kreiran. Pokušajte ponovo.',
            'Could not create the event. Try again.',
          ),
        );
      }
    } finally {
      title.dispose();
    }
  }

  Future<void> _report() async {
    final community = _details?.community;
    if (community == null) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => ReportItemScreen(
          api: widget.api,
          initialCommunityId: community.id,
          initialCommunityName: community.name,
        ),
      ),
    );
    if (mounted) _load();
  }

  void _message(String message) => context.showMessage(message);

  @override
  Widget build(BuildContext context) {
    final details = _details;
    return Scaffold(
      backgroundColor: context.pageCanvas,
      appBar: AppBar(
        backgroundColor: context.pageCanvas,
        title: Text(
          details?.community.name ?? context.tr('Zajednica', 'Community'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          if (_isAdmin)
            IconButton(
              tooltip: context.tr('Pozovi članove', 'Invite members'),
              onPressed: _openInvite,
              icon: const Icon(Icons.person_add_alt_1_outlined),
            ),
          PopupMenuButton<String>(
            enabled: !_changingMembership,
            onSelected: (value) {
              if (value == 'refresh') _load();
              if (value == 'leave') _changeMembership(leave: true);
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                value: 'refresh',
                child: Text(context.tr('Osvježi', 'Refresh')),
              ),
              if (_isMember)
                PopupMenuItem(
                  value: 'leave',
                  child: Text(
                    context.tr('Napusti zajednicu', 'Leave community'),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null || details == null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(_error ?? context.tr('Nije pronađeno.', 'Not found.')),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: _load,
                    child: Text(context.tr('Pokušaj ponovo', 'Try again')),
                  ),
                ],
              ),
            )
          : SafeArea(
              top: false,
              bottom: false,
              child: CommunityContent(child: _body(details)),
            ),
      bottomNavigationBar: details == null || _loading || _error != null
          ? null
          : SafeArea(
              top: false,
              child: ColoredBox(
                color: context.panelColor,
                child: CommunityContent(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: !_isMember
                        ? FilledButton(
                            onPressed:
                                _changingMembership ||
                                    details.community.isPrivate
                                ? null
                                : () => _changeMembership(leave: false),
                            child: Text(context.tr('Pridruži se', 'Join')),
                          )
                        : Row(
                            children: [
                              if (_isAdmin) ...[
                                OutlinedButton.icon(
                                  onPressed: _openInvite,
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 56),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                  ),
                                  icon: const Icon(Icons.person_add_alt_1),
                                  label: Text(
                                    context.tr('Pozovi', 'Invite'),
                                    maxLines: 1,
                                    softWrap: false,
                                  ),
                                ),
                                const SizedBox(width: 8),
                              ],
                              Expanded(
                                child: FilledButton(
                                  onPressed: _report,
                                  style: profileButtonStyle(
                                    background: LostlyColors.signal,
                                  ),
                                  child: Text(
                                    context.tr(
                                      'Prijavi u grupi',
                                      'Report in group',
                                    ),
                                    textAlign: TextAlign.center,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _body(CommunityDetails details) {
    final community = details.community;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      children: [
        Row(
          children: [
            CommunityCategoryIcon(category: community.category, size: 54),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    children: [
                      _tag(
                        context,
                        communityCategoryName(context, community.category),
                        const Color(0xFFDCE7FF),
                        LostlyColors.info,
                        communityCategoryIcon(community.category),
                      ),
                      _tag(
                        context,
                        community.isPrivate
                            ? context.tr('Privatna', 'Private')
                            : context.tr('Javna', 'Public'),
                        Theme.of(context).colorScheme.surfaceContainerHigh,
                        context.panelMuted,
                        community.isPrivate ? Icons.lock_outline : Icons.public,
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '${community.memberCount} ${context.tr('članova', 'members')}'
                    '${community.adminName == null ? '' : ' · ${context.tr('administrator', 'admin')} ${community.adminName}'}',
                    style: TextStyle(color: context.panelMuted, fontSize: 13),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
          ],
        ),
        if (community.activeEvent case final event?) ...[
          const SizedBox(height: 14),
          ProfileSurface(
            child: InkWell(
              onTap: () => _openEvent(community),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCE7FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.calendar_month_outlined,
                        color: LostlyColors.info,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.title,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${shortDate(context, event.startsAt)} · ${community.activeEvent?.locationText ?? context.tr('Zona događaja', 'Event zone')}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: context.panelMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right),
                  ],
                ),
              ),
            ),
          ),
        ],
        if (details.matches.isNotEmpty) ...[
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => _openMatches(details.matches),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: LostlyColors.graphite,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Row(
                children: [
                  const Icon(Icons.join_inner, color: LostlyColors.signal),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr(
                            '${community.matchCount} poklapanje u ovoj grupi',
                            '${community.matchCount} matches in this group',
                          ),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          context.tr(
                            'Prioritet imaju isti događaj i krug ljudi.',
                            'Same event and community matches are prioritised.',
                          ),
                          style: const TextStyle(
                            color: Color(0xFFBEC4CA),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right, color: LostlyColors.signal),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        CommunityTabs(
          selected: _tab,
          labels: [
            context.tr(
              'Predmeti ${details.items.length}',
              'Items ${details.items.length}',
            ),
            context.tr('Događaj', 'Event'),
            context.tr('Članovi', 'Members'),
          ],
          onChanged: (value) => setState(() => _tab = value),
        ),
        const SizedBox(height: 12),
        switch (_tab) {
          0 => _items(details),
          1 => _eventTab(community),
          _ => _members(details),
        },
      ],
    );
  }

  Widget _items(CommunityDetails details) {
    if (details.items.isEmpty) {
      return _empty(
        Icons.inventory_2_outlined,
        context.tr('Nema aktivnih predmeta.', 'No active items yet.'),
      );
    }
    return Column(
      children: [
        for (final item in details.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _CommunityReportCard(
              item: item,
              event: details.community.activeEvent,
            ),
          ),
      ],
    );
  }

  Widget _eventTab(CommunitySummary community) {
    final event = community.activeEvent;
    if (event == null) {
      return Column(
        children: [
          _empty(
            Icons.event_busy_outlined,
            context.tr('Nema aktivnog događaja.', 'No active event.'),
          ),
          if (_isAdmin)
            FilledButton.icon(
              onPressed: _createEvent,
              icon: const Icon(Icons.add),
              label: Text(context.tr('Dodaj događaj', 'Add event')),
            ),
        ],
      );
    }
    return ProfileSurface(
      child: ListTile(
        onTap: () => _openEvent(community),
        leading: const Icon(Icons.event_available, color: LostlyColors.info),
        title: Text(event.title),
        subtitle: Text(
          '${shortDate(context, event.startsAt)} – ${shortDate(context, event.endsAt)}',
        ),
        trailing: const Icon(Icons.chevron_right),
      ),
    );
  }

  Widget _members(CommunityDetails details) => Column(
    children: [
      for (final member in details.members)
        ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          leading: CircleAvatar(
            backgroundColor: const Color(0xFFD8E1E7),
            child: Text(
              member.name.isEmpty
                  ? '?'
                  : member.name.characters.first.toUpperCase(),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          title: Text(member.name),
          trailing: member.role == 'admin'
              ? _tag(
                  context,
                  context.tr('ADMIN', 'ADMIN'),
                  const Color(0xFFDCE7FF),
                  LostlyColors.info,
                  Icons.shield_outlined,
                )
              : null,
        ),
    ],
  );

  Widget _empty(IconData icon, String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 38),
    child: Column(
      children: [
        Icon(icon, size: 40, color: context.panelMuted),
        const SizedBox(height: 8),
        Text(text, style: TextStyle(color: context.panelMuted)),
      ],
    ),
  );
}

class _CommunityReportCard extends StatelessWidget {
  const _CommunityReportCard({required this.item, required this.event});

  final CommunityItem item;
  final CommunityEvent? event;

  @override
  Widget build(BuildContext context) {
    final found = item.type == 'FOUND';
    final event = this.event;
    return ProfileSurface(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 54,
              height: 54,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: ReportPhoto(
                  url: item.photoUrl,
                  placeholder: ColoredBox(
                    color: found
                        ? LostlyColors.foundSoft
                        : LostlyColors.lostSoft,
                    child: Icon(
                      found ? Icons.inventory_2_outlined : Icons.search,
                      color: found ? LostlyColors.found : LostlyColors.lost,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _tag(
                        context,
                        found
                            ? context.tr('PRONAĐENO', 'FOUND')
                            : context.tr('IZGUBLJENO', 'LOST'),
                        found ? LostlyColors.found : LostlyColors.lost,
                        Colors.white,
                        null,
                      ),
                      Text(
                        shortDate(context, item.createdAt),
                        style: TextStyle(
                          color: context.panelMuted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (event != null && item.communityEventId == event.id) ...[
                    const SizedBox(height: 5),
                    _tag(
                      context,
                      event.title,
                      const Color(0xFFDCE7FF),
                      LostlyColors.info,
                      null,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CommunityLiveEventScreen extends StatefulWidget {
  const CommunityLiveEventScreen({
    super.key,
    required this.community,
    required this.event,
    required this.api,
    required this.canReport,
  });

  final CommunitySummary community;
  final CommunityEvent event;
  final LostlyApiService api;
  final bool canReport;

  @override
  State<CommunityLiveEventScreen> createState() =>
      _CommunityLiveEventScreenState();
}

class _CommunityLiveEventScreenState extends State<CommunityLiveEventScreen> {
  final _map = MapController();

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final event = widget.event;
    final community = widget.community;
    final hasZone = event.latitude != null && event.longitude != null;
    final center = hasZone
        ? LatLng(event.latitude!, event.longitude!)
        : widget.api.searchLocation ?? const LatLng(43.8566, 18.3976);
    return Scaffold(
      backgroundColor: context.pageCanvas,
      body: LayoutBuilder(
        builder: (context, constraints) => Flex(
          direction:
              constraints.maxWidth >= 640 &&
                  constraints.maxWidth > constraints.maxHeight
              ? Axis.horizontal
              : Axis.vertical,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              flex: 6,
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: _map,
                    options: MapOptions(initialCenter: center, initialZoom: 15),
                    children: [
                      TileLayer(
                        urlTemplate:
                            'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'ba.lostly.app',
                      ),
                      if (hasZone)
                        CircleLayer(
                          circles: [
                            CircleMarker(
                              point: center,
                              radius: event.radiusMeters.toDouble(),
                              useRadiusInMeter: true,
                              color: const Color(0x332455C5),
                              borderColor: LostlyColors.info,
                              borderStrokeWidth: 2,
                            ),
                          ],
                        ),
                      MarkerLayer(
                        markers: [
                          for (final item in event.items)
                            Marker(
                              point: LatLng(item.latitude, item.longitude),
                              width: 42,
                              height: 48,
                              child: _ReportPin(type: item.type),
                            ),
                          if (hasZone)
                            Marker(
                              point: center,
                              width: 130,
                              height: 32,
                              alignment: Alignment.topCenter,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 6,
                                ),
                                decoration: const ShapeDecoration(
                                  color: Colors.white,
                                  shape: StadiumBorder(),
                                ),
                                child: Text(
                                  '${context.tr('Zona događaja', 'Event zone')}, ${event.radiusMeters} m',
                                  style: const TextStyle(
                                    color: LostlyColors.info,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      SimpleAttributionLayer.singleLink(
                        text: '© OpenStreetMap contributors',
                        textStyle: const TextStyle(
                          fontSize: 10,
                          decoration: TextDecoration.underline,
                        ),
                        alignment: Alignment.bottomLeft,
                      ),
                    ],
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          CircleAvatar(
                            backgroundColor: context.panelColor,
                            child: IconButton(
                              tooltip: context.tr('Nazad', 'Back'),
                              onPressed: () => Navigator.pop(context),
                              icon: const Icon(Icons.arrow_back),
                            ),
                          ),
                          if (hasZone)
                            CircleAvatar(
                              backgroundColor: context.panelColor,
                              child: IconButton(
                                tooltip: context.tr(
                                  'Centriraj zonu',
                                  'Center on event zone',
                                ),
                                onPressed: () => _map.move(center, 15),
                                icon: const Icon(Icons.my_location),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              flex: 4,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(17, 14, 17, 10),
                decoration: BoxDecoration(
                  color: context.panelColor,
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(22),
                  ),
                  boxShadow: profileShadow,
                ),
                child: CommunityContent(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _tag(
                              context,
                              context.tr('Događaj uživo', 'Live event'),
                              LostlyColors.signalSoft,
                              LostlyColors.graphite,
                              Icons.event_available,
                            ),
                            Text(
                              context.tr(
                                '${shortDate(context, event.startsAt)} · do ${_time(event.endsAt)}',
                                '${shortDate(context, event.startsAt)} · until ${_time(event.endsAt)}',
                              ),
                              style: TextStyle(
                                color: context.panelMuted,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          event.title,
                          style: Theme.of(context).textTheme.displaySmall
                              ?.copyWith(fontSize: 32),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              Icons.location_on_outlined,
                              color: context.panelMuted,
                              size: 17,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                '${event.locationText ?? context.tr('Lokacija događaja', 'Event location')}, ${community.name}',
                                style: TextStyle(
                                  color: context.panelMuted,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            _Statistic(
                              color: LostlyColors.lost,
                              value: event.lostCount,
                              label: context.tr('izgubljena', 'lost'),
                            ),
                            _Statistic(
                              color: LostlyColors.found,
                              value: event.foundCount,
                              label: context.tr('pronađena', 'found'),
                            ),
                            _Statistic(
                              color: LostlyColors.info,
                              value: event.matchCount,
                              label: context.tr('poklapanje', 'matches'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: context.isDark
                                ? Theme.of(context)
                                      .colorScheme
                                      .surfaceContainerHigh
                                : const Color(0xFFE9ECEE),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.info_outline,
                                color: context.panelMuted,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  context.tr(
                                    'Prijave u zoni dobijaju oznaku događaja i prvo se nude članovima grupe.',
                                    'Reports in this zone are tagged to the event and shown to community members first.',
                                  ),
                                  style: TextStyle(
                                    color: context.panelMuted,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: ColoredBox(
          color: context.panelColor,
          child: CommunityContent(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(17, 6, 17, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: Text(context.tr('Predmeti', 'Items')),
                    ),
                  ),
                  if (widget.canReport) ...[
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: () => Navigator.of(context).push<void>(
                          MaterialPageRoute<void>(
                            builder: (_) => ReportItemScreen(
                              api: widget.api,
                              initialCommunityId: community.id,
                              initialCommunityName: community.name,
                              initialEventId: event.id,
                              initialEventTitle: event.title,
                              initialLocation: event.locationText,
                              initialCenter:
                                  event.latitude == null ||
                                      event.longitude == null
                                  ? null
                                  : LatLng(event.latitude!, event.longitude!),
                              initialRadiusMeters: event.radiusMeters,
                            ),
                          ),
                        ),
                        style: profileButtonStyle(
                          background: LostlyColors.signal,
                        ),
                        child: Text(
                          context.tr('Prijavi na događaju', 'Report at event'),
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ReportPin extends StatelessWidget {
  const _ReportPin({required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final found = type == 'FOUND';
    return Container(
      decoration: BoxDecoration(
        color: found ? LostlyColors.found : LostlyColors.lost,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: profileShadow,
      ),
      child: Icon(
        found ? Icons.inventory_2_outlined : Icons.search,
        color: Colors.white,
        size: 18,
      ),
    );
  }
}

class _Statistic extends StatelessWidget {
  const _Statistic({
    required this.color,
    required this.value,
    required this.label,
  });

  final Color color;
  final int value;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
    decoration: BoxDecoration(
      color: context.isDark
          ? Theme.of(context).colorScheme.surfaceContainerHigh
          : const Color(0xFFE9ECEE),
      borderRadius: BorderRadius.circular(11),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.circle, size: 8, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            '$value $label',
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

Widget _tag(
  BuildContext context,
  String label,
  Color background,
  Color foreground,
  IconData? icon,
) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
  decoration: BoxDecoration(
    color: background,
    borderRadius: BorderRadius.circular(14),
  ),
  child: Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) ...[
        Icon(icon, size: 13, color: foreground),
        const SizedBox(width: 4),
      ],
      Flexible(
        child: Text(
          label,
          style: TextStyle(
            color: foreground,
            fontSize: 11,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  ),
);

String _time(DateTime date) =>
    '${date.toLocal().hour.toString().padLeft(2, '0')}:${date.toLocal().minute.toString().padLeft(2, '0')}';
