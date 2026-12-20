part of 'home_screen.dart';

class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(left: 8),
    child: FilledButton.tonal(
      onPressed: onRemove,
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 36),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        backgroundColor: context.selectedFilterFill,
        foregroundColor: context.selectedFilterInk,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label),
          const SizedBox(width: 8),
          const Icon(Icons.close, size: 16),
        ],
      ),
    ),
  );
}

class SearchFilters {
  const SearchFilters({
    this.status,
    this.city,
    this.category,
    this.daysBack,
    this.dates,
    this.myGroups = false,
    this.center,
    this.communityId,
    this.communityName,
    this.radiusKm = 2,
  });

  final String? status;
  final String? city;
  final String? category;
  final int? daysBack;
  final DateTimeRange? dates;
  final bool myGroups;
  final LatLng? center;
  DateTime? get until => dates == null
      ? null
      : DateTime(dates!.end.year, dates!.end.month, dates!.end.day + 1);

  /// Samo zajednice čiji je korisnik trenutno član.
  final String? communityId;
  final String? communityName;
  final double? radiusKm;

  Future<List<ItemReport>> search(
    LostlyApiService api,
    String query, {
    bool oldest = false,
  }) {
    final today = DateUtils.dateOnly(DateTime.now());
    return api.getReports(
      query: query,
      status: status,
      city: city,
      category: category,
      communityId: communityId,
      myGroups: myGroups,
      daysBack: daysBack == 1 ? null : daysBack,
      from: daysBack == 1 ? today : dates?.start,
      until: daysBack == 1
          ? DateTime(today.year, today.month, today.day + 1)
          : until,
      radiusKm: radiusKm,
      location: center,
      oldest: oldest,
    );
  }

  SearchFilters copyWith({
    String? status,
    String? city,
    String? category,
    int? daysBack,
    String? communityId,
    String? communityName,
    double? radiusKm,
    DateTimeRange? dates,
    bool clearDates = false,
    bool? myGroups,
    LatLng? center,
    bool clearRadius = false,
    bool clearStatus = false,
    bool clearCategory = false,
    bool clearDaysBack = false,
    bool clearCommunity = false,
  }) => SearchFilters(
    city: city ?? this.city,
    status: clearStatus ? null : status ?? this.status,
    category: clearCategory ? null : category ?? this.category,
    center: center ?? this.center,
    myGroups: myGroups ?? this.myGroups,
    dates: clearDates || daysBack != null ? null : dates ?? this.dates,
    daysBack: clearDaysBack || dates != null ? null : daysBack ?? this.daysBack,
    communityId: clearCommunity ? null : communityId ?? this.communityId,
    communityName: clearCommunity ? null : communityName ?? this.communityName,
    radiusKm: clearRadius ? null : radiusKm ?? this.radiusKm,
  );
}

class SearchResultsScreen extends StatefulWidget {
  const SearchResultsScreen({
    super.key,
    required this.api,
    required this.user,
    required this.query,
    required this.filters,
  });

  final LostlyApiService api;
  final LostlyUser user;
  final String query;
  final SearchFilters filters;

  @override
  State<SearchResultsScreen> createState() => _SearchResultsScreenState();
}

class _SearchResultsScreenState extends State<SearchResultsScreen> {
  late SearchFilters _filters;
  late final _searchInput = TextEditingController(text: widget.query);
  @override
  void dispose() {
    _searchInput.dispose();
    super.dispose();
  }

  bool _oldest = false;
  late Future<List<ItemReport>> _reports;

  @override
  void initState() {
    super.initState();
    _filters = widget.filters;
    _reports = _loadReports();
  }

  Future<List<ItemReport>> _loadReports() =>
      _filters.search(widget.api, _searchInput.text.trim(), oldest: _oldest);

  void _reloadReports() {
    final reports = _loadReports();
    setState(() {
      _reports = reports;
    });
  }

  void _changeFilters(SearchFilters Function(SearchFilters) update) {
    setState(() {
      _filters = update(_filters);
      _reports = _loadReports();
    });
  }

  Future<void> _showFilters() async {
    FocusScope.of(context).unfocus();
    final filters = await showSearchFilters(
      context,
      widget.api,
      _searchInput.text.trim(),
      _filters,
    );
    if (!mounted) return;
    if (filters == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _filters = filters;
      _reports = _loadReports();
    });
  }

  /// Otvara mapu s istom pretragom i filterima.
  MapScreen _map() => MapScreen(
    api: widget.api,
    user: widget.user,
    query: _searchInput.text.trim(),
    filters: _filters,
    oldest: _oldest,
  );

  void _openMap() =>
      Navigator.of(context)
          .push<void>(MaterialPageRoute<void>(builder: (_) => _map()));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: context.pageCanvas,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.arrow_back),
                  ),
                  Expanded(
                    child: _SearchEntry(
                      controller: _searchInput,
                      onSearch: _reloadReports,
                      onFilters: _showFilters,
                    ),
                  ),
                  IconButton(
                    tooltip: context.tr('Mapa', 'Map'),
                    onPressed: _openMap,
                    icon: const Icon(Icons.map_outlined),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                scrollDirection: Axis.horizontal,
                children: [
                  OutlinedButton.icon(
                    onPressed: _showFilters,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 36),
                    ),
                    icon: const Icon(Icons.tune, size: 18),
                    label: Text('${_activeFilterCount(_filters)}'),
                  ),
                  if (_filters.myGroups)
                    _ActiveFilterChip(
                      label: context.tr('Moje zajednice', 'My communities'),
                      onRemove: () =>
                          _changeFilters((f) => f.copyWith(myGroups: false)),
                    ),
                  if (_filters.status != null)
                    _ActiveFilterChip(
                      label: _filters.status == 'LOST'
                          ? context.tr('Izgubljeno', 'Lost')
                          : context.tr('Pronađeno', 'Found'),
                      onRemove: () => _changeFilters(
                        (filters) => filters.copyWith(clearStatus: true),
                      ),
                    ),
                  if (_filters.category != null)
                    _ActiveFilterChip(
                      label: context.categoryLabel(_filters.category!),
                      onRemove: () => _changeFilters(
                        (filters) => filters.copyWith(clearCategory: true),
                      ),
                    ),
                  if (_filters.daysBack != null)
                    _ActiveFilterChip(
                      label: _dateFilterLabel(context, _filters.daysBack!),
                      onRemove: () => _changeFilters(
                        (filters) => filters.copyWith(clearDaysBack: true),
                      ),
                    ),
                  if (_filters.dates case final range?)
                    _ActiveFilterChip(
                      label: _rangeLabel(context, range),
                      onRemove: () =>
                          _changeFilters((f) => f.copyWith(clearDates: true)),
                    ),
                  if (_filters.communityId != null)
                    _ActiveFilterChip(
                      label:
                          _filters.communityName ??
                          context.tr('Zajednica', 'Community'),
                      onRemove: () => _changeFilters(
                        (filters) => filters.copyWith(clearCommunity: true),
                      ),
                    ),
                  if (_filters.radiusKm != null)
                    _ActiveFilterChip(
                      label: formatRadius(_filters.radiusKm!),
                      onRemove: () => _changeFilters(
                        (filters) => filters.copyWith(clearRadius: true),
                      ),
                    ),
                ],
              ),
            ),
            FutureBuilder<List<ItemReport>>(
              future: _reports,
              builder: (context, snapshot) {
                final reports = snapshot.data;
                return Expanded(
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const Center(child: CircularProgressIndicator())
                      : snapshot.hasError
                      ? _LoadError(onRetry: _reloadReports)
                      : reports == null || reports.isEmpty
                      ? const Center(
                          child: LocalizedText(
                            'Nema rezultata pretrage.',
                            'No search results.',
                          ),
                        )
                      : Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.fromLTRB(20, 4, 20, 10),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text.rich(
                                      TextSpan(
                                        children: [
                                          TextSpan(
                                            text: context.tr(
                                              '${reports.length} rezultata ',
                                              '${reports.length} results ',
                                            ),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          if (_filters.radiusKm != null)
                                            TextSpan(
                                              text: context.tr(
                                                'u krugu od ${formatRadius(_filters.radiusKm!)}',
                                                'within ${formatRadius(_filters.radiusKm!)}',
                                              ),
                                              style: TextStyle(
                                                color: context.panelMuted,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      minimumSize: Size.zero,
                                    ),
                                    onPressed: () => setState(() {
                                      _oldest = !_oldest;
                                      _reports = _loadReports();
                                    }),
                                    icon: const Icon(Icons.swap_vert, size: 18),
                                    label: Text(
                                      _oldest
                                          ? context.tr('Najstarije', 'Oldest')
                                          : context.tr('Najnovije', 'Newest'),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Expanded(
                              child: ListView.separated(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  6,
                                  20,
                                  20,
                                ),
                                itemCount: reports.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 10),
                                itemBuilder: (context, index) => _ReportCard(
                                  api: widget.api,
                                  report: reports[index],
                                  compact: true,
                                  onChanged: _reloadReports,
                                ),
                              ),
                            ),
                          ],
                        ),
                );
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: LostlyNavigation(
        apiService: widget.api,
        selectedIndex: 0,
        user: widget.user,
        map: _map,
      ),
    );
  }
}

/// Otvara filtere; vraća null ako korisnik odustane.
Future<SearchFilters?> showSearchFilters(
  BuildContext context,
  LostlyApiService api,
  String query,
  SearchFilters filters,
) => showModalBottomSheet<SearchFilters>(
  context: context,
  isScrollControlled: true,
  backgroundColor: Colors.transparent,
  builder: (_) =>
      _SearchFiltersSheet(api: api, query: query, initialFilters: filters),
);

class _SearchFiltersSheet extends StatefulWidget {
  const _SearchFiltersSheet({
    required this.api,
    required this.query,
    required this.initialFilters,
  });

  final LostlyApiService api;
  final String query;
  final SearchFilters initialFilters;

  @override
  State<_SearchFiltersSheet> createState() => _SearchFiltersSheetState();
}

class _SearchFiltersSheetState extends State<_SearchFiltersSheet> {
  late SearchFilters _filters;
  late final Future<List<String>> _categories;
  late final Future<List<CommunitySummary>> _communities;
  int? _count;
  var _countRequest = 0;
  static const _radii = <double?>[0.5, 1, 2, 5, 10, 25, null];
  String? _error;

  @override
  void initState() {
    super.initState();
    _filters = widget.initialFilters;
    _categories = widget.api.getCategories();
    _communities = widget.api.getMyCommunities();
    _refreshCount();
  }

  Future<void> _pickCenter() async {
    final initial =
        _filters.center ??
        widget.api.searchLocation ??
        const LatLng(AppConfig.searchLatitude, AppConfig.searchLongitude);
    LatLng selected = initial;
    final point = await showDialog<LatLng>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('Centar pretrage', 'Search centre')),
        content: SizedBox(
          width: 320,
          height: 260,
          child: StatefulBuilder(
            builder: (ctx, update) => FlutterMap(
              options: MapOptions(
                initialCenter: initial,
                initialZoom: 14,
                onTap: (_, point) => update(() => selected = point),
              ),
              children: [
                _mapTiles(),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: selected,
                      child: const Icon(
                        Icons.location_pin,
                        color: LostlyColors.lost,
                      ),
                    ),
                  ],
                ),
                SimpleAttributionLayer.singleLink(
                  text: '© OpenStreetMap contributors',
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (widget.api.preferences.value.locationMode == 'while_using')
            TextButton(
              onPressed: () async {
                final point = await widget.api.locate(requestPermission: true);
                if (ctx.mounted && point != null) {
                  Navigator.pop(ctx, point);
                }
              },
              child: Text(ctx.tr('Moja lokacija', 'My location')),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, selected),
            child: Text(ctx.tr('Primijeni', 'Apply')),
          ),
        ],
      ),
    );
    if (mounted && point != null) {
      _change((f) => f.copyWith(center: point));
    }
  }

  Future<void> _refreshCount() async {
    final requestId = ++_countRequest;
    setState(() {
      _count = null;
      _error = null;
    });
    try {
      final reports = await _filters.search(widget.api, widget.query);
      if (mounted && requestId == _countRequest) {
        setState(() => _count = reports.length);
      }
    } on LostlyApiException catch (error) {
      if (mounted && requestId == _countRequest) {
        setState(() => _error = error.message);
      }
    }
  }

  void _change(SearchFilters Function(SearchFilters) update) {
    setState(() => _filters = update(_filters));
    _refreshCount();
  }

  @override
  Widget build(BuildContext context) {
    final fill = context.selectedFilterFill;
    final ink = context.selectedFilterInk;
    return ChipTheme(
      data: Theme.of(context).chipTheme.copyWith(
        backgroundColor: context.panelColor,
        selectedColor: fill,
        secondarySelectedColor: fill,
        checkmarkColor: ink,
        secondaryLabelStyle: TextStyle(color: ink),
        labelStyle: TextStyle(
          color: WidgetStateColor.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? ink : context.panelText,
          ),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: SafeArea(
        top: false,
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(context).height * 0.9,
          ),
          decoration: BoxDecoration(
            color: context.panelColor,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              Container(
                margin: const EdgeInsets.only(top: 10),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: const Color(0xFFB8BEC3),
                  borderRadius: BorderRadius.circular(5),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(
                  children: [
                    const Expanded(
                      child: LocalizedText(
                        'Filteri',
                        'Filters',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          _change((_) => const SearchFilters(radiusKm: null)),
                      child: const LocalizedText('Očisti sve', 'Clear all'),
                    ),
                    IconButton(
                      tooltip: context.tr('Otkaži', 'Cancel'),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  children: [
                    const _FilterHeading('Vrsta prijave', 'Report type'),
                    const SizedBox(height: 10),
                    SegmentedButton<String?>(
                      style: SegmentedButton.styleFrom(
                        selectedBackgroundColor: fill,
                        selectedForegroundColor: ink,
                      ),
                      segments: const [
                        ButtonSegment(
                          value: null,
                          label: LocalizedText('Sve', 'All'),
                        ),
                        ButtonSegment(
                          value: 'LOST',
                          label: LocalizedText('Izgubljeno', 'Lost'),
                        ),
                        ButtonSegment(
                          value: 'FOUND',
                          label: LocalizedText('Pronađeno', 'Found'),
                        ),
                      ],
                      selected: {_filters.status},
                      onSelectionChanged: (selected) {
                        final status = selected.first;
                        _change(
                          (filters) => filters.copyWith(
                            status: status,
                            clearStatus: status == null,
                          ),
                        );
                      },
                      showSelectedIcon: false,
                    ),
                    const SizedBox(height: 14),
                    const _FilterHeading('Kategorija', 'Category'),
                    const SizedBox(height: 8),
                    FutureBuilder<List<String>>(
                      future: _categories,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return const LocalizedText(
                            'Kategorije se trenutno ne mogu učitati.',
                            'Categories are unavailable.',
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(12),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        return Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            for (final category in snapshot.data!)
                              FilterChip(
                                avatar: Icon(categoryIcon(category), size: 16),
                                label: Text(context.categoryLabel(category)),
                                selected: _filters.category == category,
                                onSelected: (_) => _change(
                                  (filters) => filters.copyWith(
                                    category: _filters.category == category
                                        ? null
                                        : category,
                                    clearCategory:
                                        _filters.category == category,
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    const _FilterHeading('Datum', 'Date'),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        for (final (_, days) in const [
                          ('Danas', 1),
                          ('Zadnjih 7 dana', 7),
                          ('Zadnjih 30 dana', 30),
                        ])
                          ChoiceChip(
                            label: Text(_dateFilterLabel(context, days)),
                            selected: _filters.daysBack == days,
                            onSelected: (_) => _change(
                              (filters) => filters.copyWith(
                                daysBack: _filters.daysBack == days
                                    ? null
                                    : days,
                                clearDaysBack: _filters.daysBack == days,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        icon: const Icon(
                          Icons.calendar_today_outlined,
                          size: 16,
                        ),
                        label: Text(
                          _filters.dates == null
                              ? context.tr('Odaberi datume', 'Choose dates')
                              : _rangeLabel(context, _filters.dates!),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: _filters.dates == null ? null : fill,
                          foregroundColor: _filters.dates == null ? null : ink,
                          minimumSize: const Size(0, 36),
                        ),
                        onPressed: () async {
                          final today = DateTime.now();
                          final range = await showDateRangePicker(
                            context: context,
                            firstDate: DateTime(1900),
                            lastDate: today,
                            initialDateRange: _filters.dates,
                          );
                          if (mounted && range != null) {
                            _change((f) => f.copyWith(dates: range));
                          }
                        },
                      ),
                    ),
                    const _FilterHeading('Zajednica', 'Community'),
                    const SizedBox(height: 8),
                    FutureBuilder<List<CommunitySummary>>(
                      future: _communities,
                      builder: (context, snapshot) {
                        if (snapshot.hasError) {
                          return const LocalizedText(
                            'Zajednice se trenutno ne mogu učitati.',
                            'Communities are unavailable.',
                          );
                        }
                        if (!snapshot.hasData) {
                          return const Padding(
                            padding: EdgeInsets.all(12),
                            child: Center(child: CircularProgressIndicator()),
                          );
                        }
                        return Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ChoiceChip(
                              label: LocalizedText(
                                'Sve zajednice',
                                'All communities',
                              ),
                              selected: _filters.communityId == null,
                              onSelected: (_) => _change(
                                (f) => f.copyWith(clearCommunity: true),
                              ),
                            ),
                            for (final community in snapshot.data!)
                              ChoiceChip(
                                label: Text(community.name),
                                selected: _filters.communityId == community.id,
                                onSelected: (_) => _change(
                                  (filters) =>
                                      _filters.communityId == community.id
                                      ? filters.copyWith(clearCommunity: true)
                                      : filters.copyWith(
                                          communityId: community.id,
                                          communityName: community.name,
                                        ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        const Expanded(
                          child: _FilterHeading('Lokacija', 'Location'),
                        ),
                        Text(
                          _filters.radiusKm == null
                              ? context.tr('Bez ograničenja', 'Any distance')
                              : context.tr(
                                  'U krugu od ${formatRadius(_filters.radiusKm!)}',
                                  'Within ${formatRadius(_filters.radiusKm!)}',
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        const Icon(Icons.location_on_outlined, size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _filters.center != null
                                ? '${_filters.center!.latitude.toStringAsFixed(3)}, ${_filters.center!.longitude.toStringAsFixed(3)}'
                                : widget.api.searchLocation == null
                                ? context.tr(
                                    'Centar, Sarajevo',
                                    'Central Sarajevo',
                                  )
                                : context.tr('Moja lokacija', 'My location'),
                          ),
                        ),
                        TextButton(
                          onPressed: _pickCenter,
                          child: Text(context.tr('Promijeni', 'Change')),
                        ),
                      ],
                    ),
                    Slider(
                      value: _radii
                          .indexOf(_filters.radiusKm)
                          .clamp(0, _radii.length - 1)
                          .toDouble(),
                      max: (_radii.length - 1).toDouble(),
                      divisions: _radii.length - 1,
                      onChanged: (value) => setState(() {
                        _count = null;
                        _countRequest++;
                        _filters = _filters.copyWith(
                          radiusKm: _radii[value.round()],
                          clearRadius: _radii[value.round()] == null,
                        );
                      }),
                      onChangeEnd: (_) => _refreshCount(),
                    ),
                    const Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('500 m'),
                        LocalizedText('Cijeli grad', 'Entire city'),
                      ],
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
                child: Column(
                  children: [
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          _error!,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton(
                        onPressed: _count == null
                            ? null
                            : () => Navigator.pop(context, _filters),
                        child: Text(
                          _count == null
                              ? context.tr(
                                  'Učitavanje rezultata...',
                                  'Loading results...',
                                )
                              : context.tr(
                                  'Prikaži $_count rezultata',
                                  'Show $_count results',
                                ),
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
    );
  }
}

class _FilterHeading extends StatelessWidget {
  const _FilterHeading(this.text, this.english);
  final String english;

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    context.tr(text, english),
    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
  );
}

String formatRadius(double kilometers) => kilometers < 1
    ? '${(kilometers * 1000).round()} m'
    : '${kilometers.toStringAsFixed(kilometers % 1 == 0 ? 0 : 1)} km';

int _activeFilterCount(SearchFilters filters) =>
    (filters.myGroups ? 1 : 0) +
    (filters.status == null ? 0 : 1) +
    (filters.category == null ? 0 : 1) +
    (filters.daysBack == null && filters.dates == null ? 0 : 1) +
    (filters.communityId == null ? 0 : 1) +
    (filters.radiusKm == null ? 0 : 1);

String _dateFilterLabel(BuildContext context, int days) => switch (days) {
  1 => context.tr('Danas', 'Today'),
  7 => context.tr('Zadnjih 7 dana', 'Last 7 days'),
  _ => context.tr('Zadnjih 30 dana', 'Last 30 days'),
};

String _rangeLabel(BuildContext context, DateTimeRange range) {
  final format = MaterialLocalizations.of(context).formatCompactDate;
  return '${format(range.start)} – ${format(range.end)}';
}

TileLayer _mapTiles() => TileLayer(
  urlTemplate: const String.fromEnvironment(
    'MAP_TILE_URL',
    defaultValue: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  ),
  userAgentPackageName: 'ba.lostly.app',
);
