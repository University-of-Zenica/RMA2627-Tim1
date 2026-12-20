import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app/language.dart';
import '../components/profile_surface.dart';
import '../components/report_photo.dart';
import '../config/config.dart';
import '../models/item_report.dart';
import '../models/lostly_user.dart';
import '../models/event_zone.dart';
import '../navigation/lostly_navigation.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'home_screen.dart';
import 'item_details_screen.dart';
import 'location_permission_screen.dart';
import '../app/messages.dart';

/// Posvjetljuje mapu i smanjuje boje da se pinovi bolje vide.
const _lightMap = ColorFilter.matrix([
  0.407, 0.629, 0.064, 0, -26, //
  0.187, 0.849, 0.064, 0, -24, //
  0.187, 0.629, 0.284, 0, -21, //
  0, 0, 0, 1, 0, //
]);

class MapScreen extends StatefulWidget {
  const MapScreen({
    super.key,
    required this.api,
    required this.user,
    this.query = '',
    this.filters = const SearchFilters(radiusKm: null),
    this.oldest = false,
  });

  final LostlyApiService api;
  final LostlyUser user;
  final String query;
  final SearchFilters filters;
  final bool oldest;

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  List<ItemReport> _reports = [];
  String? _selectedId;
  List<EventZone> _events = [];
  late SearchFilters _filters = widget.filters;
  late final _search = TextEditingController(text: widget.query);
  final _map = MapController();
  bool _detailedMap = false;
  int _loadVersion = 0;
  bool _locating = false;

  LostlyApiService get api => widget.api;
  LostlyUser get user => widget.user;

  @override
  void initState() {
    super.initState();
    _load();
    _loadEvents();
    _locate();
  }

  Future<void> _loadEvents() async {
    try {
      final events = await api.getEvents();
      if (mounted) setState(() => _events = events);
    } on LostlyApiException {
      // Mapa radi i bez zona; greške veze već prijavljuje _load.
    }
  }

  Future<void> _locate({bool requestPermission = false}) async {
    // Repeated taps while a position is being read would start more
    // lookups and permission prompts.
    if (_locating) return;
    _locating = true;
    try {
      await _findLocation(requestPermission: requestPermission);
    } finally {
      _locating = false;
    }
  }

  Future<void> _findLocation({required bool requestPermission}) async {
    final previous = api.searchLocation;
    final point = await api.locate(requestPermission: requestPermission);
    if (!mounted) return;
    if (point != null) {
      setState(() {});
      if (requestPermission) _map.move(point, 15.5);
      if (_filters.radiusKm != null &&
          _filters.center == null &&
          previous != point) {
        await _load(fit: !requestPermission);
      }
    } else {
      final selected = await LocationPermissionScreen.show(
        context,
        api: api,
        initialCenter: _reports.isNotEmpty
            ? LatLng(_reports.first.latitude!, _reports.first.longitude!)
            : null,
      );
      if (!mounted || selected == null) return;
      _map.move(selected, 15.5);
      setState(() {});
      if (_filters.radiusKm != null && _filters.center == null) {
        await _load(fit: false);
      }
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _map.dispose();
    super.dispose();
  }

  Future<void> _load({bool fit = true}) async {
    final version = ++_loadVersion;
    try {
      final reports = await _filters.search(
        api,
        _search.text.trim(),
        oldest: widget.oldest,
      );
      if (!mounted || version != _loadVersion) return;
      setState(() {
        _reports = [
          for (final report in reports)
            if (report.latitude != null && report.longitude != null) report,
        ];
      });
      if (fit) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || version != _loadVersion) return;
          final points = _reportsByPoint.keys.toList();
          if (points.isEmpty) return;
          final height = _map.camera.size.height;
          _map.fitCamera(
            CameraFit.coordinates(
              coordinates: points,
              padding: EdgeInsets.fromLTRB(
                48,
                min(144, height * .26),
                48,
                min(220, height * .35),
              ),
              maxZoom: 15.5,
            ),
          );
        });
      }
    } on LostlyApiException catch (error) {
      if (!mounted || version != _loadVersion) return;
      context.showMessage(error.message);
    }
  }

  Future<void> _openFilters() async {
    FocusScope.of(context).unfocus();
    final filters = await showSearchFilters(
      context,
      api,
      _search.text.trim(),
      _filters,
    );
    if (!mounted || filters == null) return;
    setState(() => _filters = filters);
    await _load();
  }

  bool _shows(String type) =>
      _filters.status == null || _filters.status == type;

  void _toggle(String type) {
    setState(() {
      final other = type == 'LOST' ? 'FOUND' : 'LOST';
      _filters = _filters.status == null
          ? _filters.copyWith(status: other)
          : _filters.copyWith(clearStatus: true);
    });
    _load();
  }

  Widget _statusChip(String type, String label, Color color) {
    final count = _reports.where((r) => r.type == type).length;
    // U tamnoj temi je upaljen čip bijeli, da se razlikuje od ugašenog.
    final fill = context.isDark ? Colors.white : LostlyColors.graphite;
    final ink = context.isDark ? LostlyColors.graphite : Colors.white;
    return FilterChip(
      avatar: Icon(Icons.circle, size: 12, color: color),
      label: Text(_shows(type) ? '$label $count' : label),
      selected: _shows(type),
      showCheckmark: false,
      selectedColor: fill,
      backgroundColor: context.panelColor,
      labelStyle: TextStyle(
        color: _shows(type) ? ink : context.panelText,
        fontWeight: FontWeight.w700,
      ),
      onSelected: (_) => _toggle(type),
    );
  }

  Widget _toolbar() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _MapSearchBar(
          controller: _search,
          onSearch: _load,
          onFilters: _openFilters,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            _statusChip(
              'LOST',
              context.tr('Izgubljeno', 'Lost'),
              LostlyColors.lost,
            ),
            _statusChip(
              'FOUND',
              context.tr('Pronađeno', 'Found'),
              LostlyColors.found,
            ),
            ActionChip(
              avatar: Icon(
                Icons.near_me_outlined,
                size: 18,
                color: context.panelText,
              ),
              label: Text(
                _filters.radiusKm == null
                    ? context.tr('Sve', 'All')
                    : formatRadius(_filters.radiusKm!),
              ),
              backgroundColor: context.panelColor,
              labelStyle: TextStyle(
                color: context.panelText,
                fontWeight: FontWeight.w700,
              ),
              onPressed: _openFilters,
            ),
          ],
        ),
      ],
    ),
  );

  List<ItemReport> get _visible =>
      _reports.where((report) => _shows(report.type)).toList();

  Map<LatLng, List<ItemReport>> get _reportsByPoint {
    final groups = <LatLng, List<ItemReport>>{};
    for (final report in _visible) {
      final point = LatLng(report.latitude!, report.longitude!);
      (groups[point] ??= []).add(report);
    }
    return groups;
  }

  /// Označena prijava, a dok korisnik ne odabere pin to je najnovija.
  ItemReport? get _selected =>
      _visible.where((r) => r.id == _selectedId).firstOrNull ??
      _visible.firstOrNull;

  Future<void> _openDetails(ItemReport report) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailsScreen(report: report, api: api),
      ),
    );
    if (mounted && changed == true) await _load(fit: false);
  }

  /// Tačka na zadanoj udaljenosti i uglu od centra događaja.
  LatLng _around(EventZone event, double bearing) => const Distance().offset(
    LatLng(event.latitude, event.longitude),
    event.radius,
    bearing,
  );

  /// Isprekidani krug; flutter_map to podržava samo za poligone.
  Polygon _zone(EventZone event) => Polygon(
    points: [
      for (var angle = 0.0; angle < 360; angle += 5) _around(event, angle),
    ],
    color: LostlyColors.info.withValues(alpha: 0.12),
    borderColor: LostlyColors.info,
    borderStrokeWidth: 2.5,
    pattern: StrokePattern.dashed(segments: const [8, 6]),
  );

  /// Oznaka na vrhu zone.
  Marker _zoneLabel(EventZone event) => Marker(
    point: _around(event, 0),
    width: 260,
    height: 36,
    child: Center(
      child: _ZoneLabel(
        text: context.tr(
          '${event.name}, zona ${event.radius} m',
          '${event.name}, ${event.radius} m zone',
        ),
      ),
    ),
  );

  Future<void> _chooseReport(List<ItemReport> reports) async {
    final report = await showModalBottomSheet<ItemReport>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final report in reports)
              ListTile(
                leading: Icon(
                  categoryIcon(report.category),
                  color: report.isFound
                      ? LostlyColors.found
                      : LostlyColors.lost,
                ),
                title: Text(report.title),
                subtitle: Text(
                  report.isFound
                      ? context.tr('Pronađeno', 'Found')
                      : context.tr('Izgubljeno', 'Lost'),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.pop(context, report),
              ),
          ],
        ),
      ),
    );
    if (!mounted || report == null) return;
    setState(() => _selectedId = report.id);
    await _openDetails(report);
  }

  Marker _marker(
    LatLng point,
    List<ItemReport> reports, {
    ItemReport? selection,
  }) {
    final report = selection ?? reports.first;
    final selected = selection != null;
    final size = selected ? 60.0 : 44.0;
    final multiple = reports.length > 1;
    return Marker(
      point: point,
      // Kvadrat okrenut za 45° zauzima dijagonalu, a vrh pokazuje na lokaciju.
      width: size * sqrt2,
      height: size * sqrt2,
      alignment: Alignment.topCenter,
      child: GestureDetector(
        // Prvi dodir označi pin, drugi otvara detalje.
        onTap: () {
          if (multiple) {
            _chooseReport(reports);
          } else if (selected) {
            _openDetails(report);
          } else {
            setState(() => _selectedId = report.id);
          }
        },
        child: Tooltip(
          message: multiple
              ? context.tr(
                  '${reports.length} prijave na ovoj lokaciji',
                  '${reports.length} reports at this location',
                )
              : report.title,
          child: Stack(
            fit: StackFit.expand,
            children: [
              _MapPin(report: report, size: size),
              if (multiple)
                Positioned(
                  top: 4,
                  right: 4,
                  child: CircleAvatar(
                    radius: 12,
                    backgroundColor: LostlyColors.graphite,
                    foregroundColor: Colors.white,
                    child: Text('${reports.length}'),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _showMapCredits() {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('© OpenStreetMap contributors'),
        content: const SelectableText(
          'Open Database License (ODbL)\nhttps://www.openstreetmap.org/copyright',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    final groups = _reportsByPoint;
    final selectedPoint = selected == null
        ? null
        : LatLng(selected.latitude!, selected.longitude!);
    return Scaffold(
      body: Stack(
        children: [
          FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter:
                  _filters.center ??
                  api.searchLocation ??
                  const LatLng(
                    AppConfig.searchLatitude,
                    AppConfig.searchLongitude,
                  ),
              initialZoom: 15.5,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'ba.lostly.app',
                tileBuilder: _detailedMap
                    ? null
                    : (_, tile, _) =>
                          ColorFiltered(colorFilter: _lightMap, child: tile),
              ),
              PolygonLayer(
                polygons: [for (final event in _events) _zone(event)],
              ),
              MarkerLayer(
                markers: [
                  for (final event in _events) _zoneLabel(event),
                  if (api.searchLocation case final point?)
                    Marker(
                      point: point,
                      width: 48,
                      height: 48,
                      child: const _LocationDot(),
                    ),
                  // Označeni pin se crta zadnji da bude iznad ostalih.
                  for (final entry in groups.entries)
                    if (entry.key != selectedPoint)
                      _marker(entry.key, entry.value),
                  if (selectedPoint != null)
                    _marker(
                      selectedPoint,
                      groups[selectedPoint]!,
                      selection: selected,
                    ),
                ],
              ),
              SimpleAttributionLayer.singleLink(
                text: '© OpenStreetMap contributors',
                textStyle: const TextStyle(
                  fontSize: 11,
                  decoration: TextDecoration.underline,
                ),
                alignment: Alignment.bottomLeft,
                onTap: _showMapCredits,
              ),
            ],
          ),
          SafeArea(child: _toolbar()),
          Positioned(
            left: 12,
            right: 12,
            bottom: 28,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _MapButton(
                  icon: Icons.layers_outlined,
                  tooltip: context.tr(
                    'Promijeni izgled mape',
                    'Change map style',
                  ),
                  onPressed: () => setState(() => _detailedMap = !_detailedMap),
                ),
                const SizedBox(height: 10),
                _MapButton(
                  icon: Icons.my_location,
                  tooltip: context.tr('Moja lokacija', 'My location'),
                  onPressed: () => _locate(requestPermission: true),
                ),
                if (selected case final report?) ...[
                  const SizedBox(height: 12),
                  _ReportTag(
                    report: report,
                    location: api.searchLocation,
                    onOpen: () => _openDetails(report),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: LostlyNavigation(
        apiService: api,
        selectedIndex: 1,
        user: user,
      ),
    );
  }
}

class _MapSearchBar extends StatelessWidget {
  const _MapSearchBar({
    required this.controller,
    required this.onSearch,
    required this.onFilters,
  });

  final TextEditingController controller;
  final VoidCallback onSearch;
  final VoidCallback onFilters;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Material(
          color: context.panelColor,
          elevation: 3,
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 56,
            child: TextField(
              controller: controller,
              textInputAction: TextInputAction.search,
              textAlignVertical: TextAlignVertical.center,
              onSubmitted: (_) => onSearch(),
              expands: true,
              maxLines: null,
              decoration: InputDecoration(
                hintText: context.tr(
                  'Traži u ovom području',
                  'Search this area',
                ),
                prefixIcon: const Icon(Icons.search),
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
        ),
      ),
      const SizedBox(width: 12),
      _MapButton(
        icon: Icons.tune,
        tooltip: context.tr('Filteri', 'Filters'),
        onPressed: onFilters,
      ),
    ],
  );
}

class _MapButton extends StatelessWidget {
  const _MapButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: context.panelColor,
    elevation: 3,
    borderRadius: BorderRadius.circular(18),
    child: SizedBox.square(
      dimension: 56,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        icon: Icon(icon),
      ),
    ),
  );
}

/// Plava tačka koja pokazuje gdje je korisnik.
class _LocationDot extends StatelessWidget {
  const _LocationDot();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: LostlyColors.info.withValues(alpha: 0.2),
      shape: BoxShape.circle,
    ),
    child: Center(
      child: Container(
        width: 22,
        height: 22,
        decoration: BoxDecoration(
          color: LostlyColors.info,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 4),
        ),
      ),
    ),
  );
}

class _ZoneLabel extends StatelessWidget {
  const _ZoneLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 2,
    shape: const StadiumBorder(),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.track_changes, size: 18, color: LostlyColors.info),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: LostlyColors.info,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _MapPin extends StatelessWidget {
  const _MapPin({required this.report, required this.size});

  final ItemReport report;
  final double size;

  @override
  Widget build(BuildContext context) {
    final round = Radius.circular(size / 2);
    return Center(
      child: Transform.rotate(
        angle: pi / 4,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: report.isFound ? LostlyColors.found : LostlyColors.lost,
            border: Border.all(color: Colors.white, width: 3),
            borderRadius: BorderRadius.only(
              topLeft: round,
              topRight: round,
              bottomLeft: round,
              bottomRight: const Radius.circular(4),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 8,
                offset: Offset(2, 2),
              ),
            ],
          ),
          child: Transform.rotate(
            angle: -pi / 4,
            child: Icon(
              categoryIcon(report.category),
              color: Colors.white,
              size: size * 0.5,
              semanticLabel: report.isFound
                  ? context.tr('Pronađeno', 'Found')
                  : context.tr('Izgubljeno', 'Lost'),
            ),
          ),
        ),
      ),
    );
  }
}

/// Kartica označene prijave u obliku privjesnice.
class _ReportTag extends StatelessWidget {
  const _ReportTag({
    required this.report,
    required this.location,
    required this.onOpen,
  });

  final ItemReport report;
  final LatLng? location;
  final VoidCallback onOpen;

  /// Udaljenost od korisnika, a bez njegove lokacije od centra grada.
  String _distance(BuildContext context) {
    const centre = LatLng(AppConfig.searchLatitude, AppConfig.searchLongitude);
    final metres = const Distance()(
      location ?? centre,
      LatLng(report.latitude!, report.longitude!),
    );
    final value = metres < 1000
        ? '${metres.round()} m'
        : '${(metres / 1000).toStringAsFixed(1)} km';
    return location == null
        ? context.tr('$value od centra', '$value from the centre')
        : context.tr('$value od vas', '$value from you');
  }

  Widget _hole(BuildContext context) =>
      CircleAvatar(radius: 7, backgroundColor: context.pageCanvas);

  @override
  Widget build(BuildContext context) {
    final muted = TextStyle(color: context.panelMuted);
    return Material(
      color: context.panelColor,
      elevation: 6,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 14, 16, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _hole(context),
                  const SizedBox(width: 10),
                  _photo(),
                  const SizedBox(width: 14),
                  Expanded(child: _info(context)),
                ],
              ),
            ),
            // Perforacija s rupicama na krajevima.
            Row(
              children: [
                _hole(context),
                Expanded(
                  child: Row(
                    children: [
                      for (var i = 0; i < 40; i++)
                        Expanded(
                          child: Container(
                            height: 1.5,
                            margin: const EdgeInsets.symmetric(horizontal: 1.5),
                            color: context.panelOutline,
                          ),
                        ),
                    ],
                  ),
                ),
                _hole(context),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(34, 8, 12, 12),
              child: Row(
                children: [
                  Icon(Icons.directions_walk, color: context.panelMuted),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_distance(context), style: muted)),
                  Text(
                    context.tr('Pogledaj', 'View'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _photo() => ClipRRect(
    borderRadius: BorderRadius.circular(14),
    child: Container(
      width: 84,
      height: 84,
      color: LostlyColors.graphite,
      child: ReportPhoto(
        url: report.photoUrl,
        placeholder: Icon(
          categoryIcon(report.category),
          color: Colors.white70,
          size: 36,
        ),
      ),
    ),
  );

  Widget _info(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 4,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: report.isFound ? LostlyColors.found : LostlyColors.lost,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              report.isFound
                  ? context.tr('PRONAĐENO', 'FOUND')
                  : context.tr('IZGUBLJENO', 'LOST'),
              style: const TextStyle(
                color: Colors.white,
                fontFamily: 'Barlow Condensed',
                fontWeight: FontWeight.w700,
                letterSpacing: 1,
              ),
            ),
          ),
          Text(
            timeAgo(context, report.createdAt),
            style: TextStyle(color: context.panelMuted, fontSize: 13),
          ),
        ],
      ),
      const SizedBox(height: 6),
      Text(
        report.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: context.pageCanvas,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              locationTag(report),
              style: const TextStyle(
                fontFamily: 'Barlow Condensed',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              report.location ?? report.category,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: context.panelMuted),
            ),
          ),
        ],
      ),
    ],
  );
}
