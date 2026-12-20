import '../components/profile_surface.dart';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../models/community.dart';
import '../models/item_report.dart';
import '../models/lostly_user.dart';
import '../navigation/lostly_navigation.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import '../config/config.dart';
import 'chat_list_screen.dart';
import 'communities_screen.dart';
import 'report_item_screen.dart';
import '../app/language.dart';
import '../components/report_photo.dart';
import '../components/skeleton_report_card.dart';
import 'profile_screen.dart';
import 'item_details_screen.dart';
import 'map_screen.dart';
import 'matches_screen.dart';
import 'notifications_screen.dart';

part 'search_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.user, this.apiService});

  final LostlyUser user;
  final LostlyApiService? apiService;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

extension on BuildContext {
  Color get selectedFilterFill => isDark ? Colors.white : Colors.black;
  Color get selectedFilterInk => isDark ? Colors.black : Colors.white;
}

class _HomeScreenState extends State<HomeScreen> {
  late final LostlyApiService _api;
  late LostlyUser _user;
  final _queryController = TextEditingController();
  late Future<List<ItemReport>> _reports;
  late Future<MatchSummary?> _matches;

  @override
  void initState() {
    super.initState();
    _api = widget.apiService ?? LostlyApiService.shared;
    _api.reportsChanged.addListener(_reportsChanged);
    _api.offlineStatus.addListener(_offlineChanged);
    _api.cachedReportsSyncedAt.addListener(_offlineChanged);
    _user = widget.user;
    _reload();
  }

  String? _city;

  Future<void> _pickCity() async {
    final selection = await showModalBottomSheet<(String?,)>(
      context: context,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final city in <String?>[
              null,
              'Sarajevo',
              'Banja Luka',
              'Bihać',
              'Mostar',
              'Tuzla',
              'Zenica',
              'Travnik',
            ])
              ListTile(
                title: Text(city ?? context.tr('Svi gradovi', 'All cities')),
                trailing: city == _city ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(context, (city,)),
              ),
          ],
        ),
      ),
    );
    if (!mounted || selection == null || selection.$1 == _city) return;
    setState(() {
      _city = selection.$1;
      _reload();
    });
  }

  bool _oldestFirst = false;
  void _reportsChanged() => setState(_reload);

  void _offlineChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _openMatches() async {
    await Navigator.of(
      context,
    ).push<void>(MaterialPageRoute(builder: (_) => MatchesScreen(api: _api)));
    if (!mounted) return;
    setState(() {
      _matches = _loadMatches();
    });
  }

  Future<MatchSummary?> _loadMatches() async {
    try {
      return await _api.getMatchSummary();
    } on LostlyApiException {
      return null;
    }
  }

  void _reload() {
    _reports = _api.getReports(oldest: _oldestFirst, city: _city);
    _matches = _loadMatches();
  }

  @override
  void dispose() {
    _api.reportsChanged.removeListener(_reportsChanged);
    _api.offlineStatus.removeListener(_offlineChanged);
    _api.cachedReportsSyncedAt.removeListener(_offlineChanged);
    _queryController.dispose();
    super.dispose();
  }

  Future<void> _openResults({
    SearchFilters filters = const SearchFilters(),
  }) async {
    final query = _queryController.text.trim();
    FocusScope.of(context).unfocus();
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => SearchResultsScreen(
          api: _api,
          user: _user,
          query: query,
          filters: _withCity(filters),
        ),
      ),
    );
    if (!mounted) return;
    _queryController.clear();
    await _refreshHome();
  }

  Future<void> _refreshHome() async {
    final user = await _api.restoreSession();
    if (!mounted) return;
    setState(() {
      if (user != null) _user = user;
      _reload();
    });
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ProfileScreen(user: _user, apiService: _api),
      ),
    );
    await _refreshHome();
  }

  Future<void> _openMap() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => MapScreen(
          api: _api,
          user: _user,
          filters: SearchFilters(city: _city, radiusKm: null),
          oldest: _oldestFirst,
        ),
      ),
    );
    await _refreshHome();
  }

  Future<void> _openChats() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ChatListScreen(user: _user, apiService: _api),
      ),
    );
    await _refreshHome();
  }

  Future<void> _openCommunities() async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => CommunitiesScreen(user: _user, api: _api),
      ),
    );
    if (mounted) await _refreshHome();
  }

  SearchFilters _withCity(SearchFilters filters) =>
      _city == null || filters.city != null
      ? filters
      : filters.copyWith(city: _city, clearRadius: true);

  Future<void> _openFilters() async {
    FocusScope.of(context).unfocus();
    final filters = await showSearchFilters(
      context,
      _api,
      _queryController.text.trim(),
      _withCity(const SearchFilters()),
    );
    if (!mounted) return;
    if (filters == null) {
      _queryController.clear();
      return;
    }
    await _openResults(filters: filters);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pageCanvas,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            setState(_reload);
            await _reports;
          },
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              Row(
                children: [
                  const Icon(Icons.location_on_outlined, size: 23),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _city ?? context.tr('Svi gradovi', 'All cities'),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: _pickCity,
                    icon: const Icon(Icons.expand_more, size: 18),
                    tooltip: context.tr(
                      'Promijeni lokaciju',
                      'Change search location',
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Obavijesti', 'Notifications'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => NotificationsScreen(apiService: _api),
                      ),
                    ),
                    icon: const Icon(Icons.notifications_none),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_api.offlineStatus.value) ...[
                _OfflineBanner(
                  syncedAt: _api.cachedReportsSyncedAt.value,
                  onRetry: () => setState(_reload),
                ),
                const SizedBox(height: 16),
              ],
              const LocalizedText(
                'Izgubljeno i pronađeno',
                'Lost and found',
                style: TextStyle(
                  fontFamily: 'Barlow Condensed',
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  height: 1,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 16),
              _SearchEntry(
                controller: _queryController,
                onSearch: () => _openResults(),
                onFilters: _openFilters,
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _QuickFilter(
                      label: context.tr('Sve', 'All'),
                      selected: true,
                      onTap: () => _openResults(),
                    ),
                    _QuickFilter(
                      label: context.tr('Izgubljeno', 'Lost'),
                      color: LostlyColors.lost,
                      onTap: () => _openResults(
                        filters: const SearchFilters(status: 'LOST'),
                      ),
                    ),
                    _QuickFilter(
                      label: context.tr('Pronađeno', 'Found'),
                      color: LostlyColors.found,
                      onTap: () => _openResults(
                        filters: const SearchFilters(status: 'FOUND'),
                      ),
                    ),
                    _QuickFilter(
                      label: context.tr('Moje zajednice', 'My communities'),
                      onTap: () => _openResults(
                        filters: const SearchFilters(
                          myGroups: true,
                          radiusKm: null,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              FutureBuilder<MatchSummary?>(
                future: _matches,
                builder: (context, snapshot) {
                  return InkWell(
                    onTap: _openMatches,
                    child: _MatchBanner(
                      summary: snapshot.data,
                      unavailable:
                          snapshot.connectionState == ConnectionState.done &&
                          !snapshot.hasData,
                    ),
                  );
                },
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  const Expanded(
                    child: LocalizedText(
                      'Najnovije',
                      'Newest',
                      style: TextStyle(
                        fontFamily: 'Barlow Condensed',
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  if (_api.offlineStatus.value)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.panelOutline,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 5,
                          ),
                          child: Text(
                            context.tr('Sačuvano', 'Saved'),
                            style: TextStyle(
                              color: context.panelMuted,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  TextButton(
                    onPressed: () => setState(() {
                      _oldestFirst = !_oldestFirst;
                      _reload();
                    }),
                    child: Text(
                      _oldestFirst
                          ? context.tr('Prvo najstarije', 'Oldest first')
                          : context.tr('Prvo najnovije', 'Newest first'),
                    ),
                  ),
                ],
              ),
              FutureBuilder<List<ItemReport>>(
                future: _reports,
                builder: (context, snapshot) {
                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Column(
                      children: [
                        SkeletonReportCard(),
                        SizedBox(height: 12),
                        SkeletonReportCard(),
                        SizedBox(height: 12),
                        SkeletonReportCard(),
                      ],
                    );
                  }
                  if (snapshot.hasError) {
                    return _LoadError(
                      onRetry: () => setState(() {
                        _reports = _api.getReports(
                          oldest: _oldestFirst,
                          city: _city,
                        );
                      }),
                    );
                  }
                  final reports = snapshot.data ?? const <ItemReport>[];
                  if (reports.isEmpty) {
                    return _InlineError(
                      message: context.tr(
                        'Još nema prijavljenih predmeta.',
                        'No items reported yet.',
                      ),
                    );
                  }
                  return Column(
                    children: [
                      for (final report in reports.take(8))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _ReportCard(
                            report: report,
                            compact: false,
                            onChanged: () => setState(_reload),
                            api: _api,
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _api.offlineStatus.value
            ? null
            : () => Navigator.of(context).push<bool>(
                MaterialPageRoute(builder: (_) => ReportItemScreen(api: _api)),
              ),
        backgroundColor: _api.offlineStatus.value
            ? context.panelOutline
            : LostlyColors.signal,
        foregroundColor: LostlyColors.graphite,
        icon: const Icon(Icons.add),
        label: Text(context.tr('Prijavi predmet', 'Report an item')),
      ),
      bottomNavigationBar: LostlyNavigation(
        apiService: _api,
        selectedIndex: 0,
        onDestinationSelected: (index) {
          if (index == 1) {
            _openMap();
          } else if (index == 2) {
            _openCommunities();
          } else if (index == 3) {
            _openChats();
          } else if (index == 4) {
            _openProfile();
          }
        },
      ),
    );
  }
}

class _OfflineBanner extends StatelessWidget {
  const _OfflineBanner({required this.syncedAt, required this.onRetry});

  final DateTime? syncedAt;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final time = syncedAt;
    final syncedTime = time == null
        ? '--:--'
        : '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF202328),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          const Icon(Icons.wifi_off, color: LostlyColors.signal, size: 23),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const LocalizedText(
                  'Nema internet veze',
                  'No internet connection',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  time == null
                      ? context.tr(
                          'Nema ranije sačuvanih prijava za prikaz.',
                          'No previously saved reports are available.',
                        )
                      : context.tr(
                          'Prikazujemo prijave sačuvane u $syncedTime',
                          'Showing reports saved at $syncedTime',
                        ),
                  style: const TextStyle(
                    color: Color(0xFFCFD2D6),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: LostlyColors.signal,
              minimumSize: const Size(54, 38),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const LocalizedText('Pokušaj', 'Retry'),
          ),
        ],
      ),
    );
  }
}

class _SearchEntry extends StatelessWidget {
  const _SearchEntry({
    required this.controller,
    required this.onSearch,
    required this.onFilters,
  });

  final TextEditingController controller;
  final VoidCallback onSearch;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.symmetric(horizontal: 12),
    decoration: BoxDecoration(
      color: context.panelColor,
      borderRadius: BorderRadius.circular(18),
      boxShadow: const [
        BoxShadow(
          color: Color(0x12000000),
          blurRadius: 10,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Row(
      children: [
        IconButton(
          tooltip: context.tr('Pretraži', 'Search'),
          onPressed: onSearch,
          icon: const Icon(
            Icons.search,
            color: LostlyColors.mutedText,
            size: 26,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextField(
            controller: controller,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => onSearch(),
            decoration: InputDecoration(
              hintText: context.tr(
                'Traži novčanik, ključeve, telefon...',
                'Search wallets, keys, phones...',
              ),
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              filled: false,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        IconButton(onPressed: onFilters, icon: const Icon(Icons.tune)),
      ],
    ),
  );
}

class _QuickFilter extends StatelessWidget {
  const _QuickFilter({
    required this.label,
    required this.onTap,
    this.color,
    this.selected = false,
  });

  final String label;
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: selected
            ? context.selectedFilterFill
            : context.panelColor,
        foregroundColor: selected
            ? context.selectedFilterInk
            : context.panelText,
        side: BorderSide(
          color: selected ? context.selectedFilterFill : context.panelOutline,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
      child: Row(
        children: [
          if (color != null) ...[
            Icon(Icons.circle, size: 9, color: color),
            const SizedBox(width: 7),
          ],
          Text(label),
        ],
      ),
    ),
  );
}

class _MatchBanner extends StatelessWidget {
  const _MatchBanner({required this.summary, required this.unavailable});

  final MatchSummary? summary;
  final bool unavailable;

  @override
  Widget build(BuildContext context) {
    final count = summary?.count;
    final group = summary?.group ?? '';
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: LostlyColors.graphite,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: LostlyColors.signal,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.link,
              size: 28,
              color: LostlyColors.graphite,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  count == null
                      ? context.tr('Moguća poklapanja', 'Possible matches')
                      : context.tr(
                          count == 1
                              ? '1 moguće poklapanje'
                              : '$count mogućih poklapanja',
                          count == 1
                              ? '1 possible match'
                              : '$count possible matches',
                        ),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (unavailable || group.isNotEmpty)
                  Text(
                    unavailable
                        ? context.tr(
                            'Poklapanja trenutno nisu dostupna.',
                            'Matches are unavailable.',
                          )
                        : context.tr(
                            'od toga u grupi $group',
                            'including matches in $group',
                          ),
                    style: const TextStyle(color: Color(0xFFADB2B5)),
                  ),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: LostlyColors.signal, size: 28),
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({
    required this.api,
    required this.report,
    required this.compact,
    required this.onChanged,
  });

  final ItemReport report;
  final bool compact;
  final VoidCallback onChanged;
  final LostlyApiService api;

  @override
  Widget build(BuildContext context) {
    final center =
        api.searchLocation ??
        const LatLng(AppConfig.searchLatitude, AppConfig.searchLongitude);
    final distance = report.latitude == null || report.longitude == null
        ? null
        : const Distance()(center, LatLng(report.latitude!, report.longitude!));
    final statusColor = report.isFound ? LostlyColors.found : LostlyColors.lost;
    return InkWell(
      onTap: () async {
        final changed = await Navigator.of(context).push<bool>(
          MaterialPageRoute(
            builder: (_) => ItemDetailsScreen(report: report, api: api),
          ),
        );
        if (context.mounted && changed == true) onChanged();
      },
      child: Container(
        padding: EdgeInsets.all(compact ? 12 : 14),
        decoration: BoxDecoration(
          color: context.panelColor,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [
            BoxShadow(
              color: Color(0x10000000),
              blurRadius: 10,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: compact ? 14 : 16,
                  height: compact ? 14 : 16,
                  margin: EdgeInsets.only(
                    top: compact ? 7 : 10,
                    right: compact ? 10 : 12,
                  ),
                  decoration: BoxDecoration(
                    color: context.pageCanvas,
                    shape: BoxShape.circle,
                  ),
                ),
                _ItemPlaceholder(report: report, size: compact ? 56 : 82),
                SizedBox(width: compact ? 12 : 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: statusColor,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              report.isFound
                                  ? context.tr('PRONAĐENO', 'FOUND')
                                  : context.tr('IZGUBLJENO', 'LOST'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          Text(
                            timeAgo(context, report.createdAt),
                            style: TextStyle(
                              color: context.panelMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 7),
                      Text(
                        report.title,
                        maxLines: compact ? 2 : 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: compact ? 16 : 17,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: Theme.of(context)
                                  .colorScheme
                                  .surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              locationTag(report),
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              report.location ?? report.category,
                              maxLines: compact ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: context.panelMuted,
                                height: 1.3,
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
            if (!compact) ...[
              const Divider(height: 24),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      report.code,
                      style: TextStyle(
                        color: context.panelMuted,
                        fontSize: 12,
                        fontFamily: 'Barlow Condensed',
                      ),
                    ),
                  ),
                  if (report.group != null)
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .secondaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          report.group!,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSecondaryContainer,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ),
                  if (distance != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: Text(
                        distance < 1000
                            ? '${distance.round()} m'
                            : '${(distance / 1000).toStringAsFixed(1)} km',
                        style: TextStyle(
                          color: context.panelMuted,
                          fontSize: 11,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ItemPlaceholder extends StatelessWidget {
  const _ItemPlaceholder({required this.report, required this.size});

  final ItemReport report;
  final double size;

  @override
  Widget build(BuildContext context) {
    final icon = categoryIcon(report.category);

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: report.isFound
            ? const Color(0xFFE3E7E8)
            : const Color(0xFFDCE4E9),
        borderRadius: BorderRadius.circular(15),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: ReportPhoto(
          url: report.photoUrl,
          placeholder: Icon(
            icon,
            size: size * 0.45,
            color: const Color(0xFF536678),
          ),
        ),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LocalizedText(
            'Podaci se trenutno ne mogu učitati.',
            'Could not load the data.',
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: onRetry,
            child: const LocalizedText('Pokušaj ponovo', 'Try again'),
          ),
        ],
      ),
    ),
  );
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 18),
    child: Center(child: Text(message)),
  );
}

IconData categoryIcon(String category) => switch (category) {
  'Ključevi' => Icons.key,
  'Telefoni i elektronika' => Icons.phone_iphone,
  'Dokumenti' => Icons.badge_outlined,
  'Nakit' => Icons.diamond_outlined,
  'Odjeća' => Icons.checkroom,
  'Ostalo' => Icons.category_outlined,
  _ => Icons.account_balance_wallet_outlined,
};

String locationTag(ItemReport r) {
  final words = (r.location ?? '').trim().toUpperCase();
  if (words.startsWith('TRAMVAJSKA STANICA MARIJIN') ||
      words.startsWith('MARIJIN DVOR')) {
    return 'MDV';
  }
  final letters = words.replaceAll(RegExp('[^A-ZČĆĐŠŽ]'), '');
  return letters.isEmpty
      ? '—'
      : letters.substring(0, letters.length.clamp(0, 3));
}

String timeAgo(BuildContext context, DateTime dateTime) {
  final difference = DateTime.now().difference(dateTime.toLocal());
  if (difference.inMinutes < 1) return context.tr('upravo', 'just now');
  if (difference.inMinutes < 60) {
    return context.tr(
      'prije ${difference.inMinutes} min',
      '${difference.inMinutes} min ago',
    );
  }
  if (difference.inHours < 24) {
    return context.tr(
      'prije ${difference.inHours} h',
      '${difference.inHours} h ago',
    );
  }
  if (difference.inDays == 1) return context.tr('Jučer', 'Yesterday');
  return context.tr(
    'prije ${difference.inDays} dana',
    '${difference.inDays} days ago',
  );
}
