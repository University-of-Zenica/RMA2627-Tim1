import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app/messages.dart';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../app/language.dart';
import '../components/profile_surface.dart';
import '../config/config.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';

class LocationPermissionScreen extends StatefulWidget {
  const LocationPermissionScreen({
    super.key,
    required this.api,
    this.initialCenter,
  });

  final LostlyApiService api;
  final LatLng? initialCenter;

  static Future<LatLng?> show(
    BuildContext context, {
    required LostlyApiService api,
    LatLng? initialCenter,
  }) => context.open<LatLng>(
    LocationPermissionScreen(api: api, initialCenter: initialCenter),
  );

  @override
  State<LocationPermissionScreen> createState() =>
      _LocationPermissionScreenState();
}

class _LocationPermissionScreenState extends State<LocationPermissionScreen> {
  bool _busy = false;
  String? _message;

  Future<void> _allow() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final point = await widget.api.locate(requestPermission: true);
      if (!mounted) return;
      if (point == null) {
        setState(
          () => _message = context.tr(
            'Lokacija nije dostupna. Provjerite GPS ili odaberite mjesto na mapi.',
            'Location is unavailable. Check GPS or choose a place on the map.',
          ),
        );
        return;
      }
      widget.api.setManualLocation(point);
      Navigator.of(context).pop(point);
    } on LostlyApiException catch (error) {
      if (mounted) setState(() => _message = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _chooseManually() async {
    final point = await context.open<LatLng>(
      LocationPickerScreen(
        initialCenter:
            widget.initialCenter ??
            widget.api.searchLocation ??
            const LatLng(AppConfig.searchLatitude, AppConfig.searchLongitude),
      ),
    );
    if (!mounted || point == null) return;
    widget.api.setManualLocation(point);
    Navigator.of(context).pop(point);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    body: SafeArea(
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight - 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  tooltip: context.tr('Zatvori', 'Close'),
                  icon: const Icon(Icons.close),
                ),
                const SizedBox(height: 8),
                const _LocationMapIllustration(),
                const SizedBox(height: 22),
                Text(
                  context.tr('Gdje se nalazite?', 'Where are you?'),
                  style: const TextStyle(
                    fontFamily: 'Barlow Condensed',
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    height: 1.05,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  context.tr(
                    'Lokacija nam treba da označimo gdje je predmet izgubljen ili pronađen i da vam pokažemo prijave u blizini.',
                    'We use your location to mark where an item was lost or found and show nearby reports.',
                  ),
                  style: TextStyle(
                    color: context.panelMuted,
                    fontSize: 14,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                _PrivacyNote(
                  icon: Icons.visibility_off_outlined,
                  text: context.tr(
                    'Drugi nikad ne vide vašu tačnu lokaciju.',
                    'Others never see your exact location.',
                  ),
                ),
                const SizedBox(height: 10),
                _PrivacyNote(
                  icon: Icons.touch_app_outlined,
                  text: context.tr(
                    'Uvijek možete i ručno odabrati mjesto na mapi.',
                    'You can always choose a place manually on the map.',
                  ),
                ),
                if (_message case final message?) ...[
                  const SizedBox(height: 12),
                  Text(
                    message,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                      fontSize: 13,
                    ),
                  ),
                ],
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: _busy ? null : _allow,
                    style: FilledButton.styleFrom(
                      backgroundColor: LostlyColors.signal,
                      foregroundColor: LostlyColors.graphite,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(13),
                      ),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    child: _busy
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const LocalizedText(
                            'Dozvoli pristup lokaciji',
                            'Allow location access',
                          ),
                  ),
                ),
                Center(
                  child: TextButton(
                    onPressed: _busy ? null : _chooseManually,
                    child: const LocalizedText(
                      'Odaberi ručno na mapi',
                      'Choose manually on map',
                      style: TextStyle(
                        color: LostlyColors.graphite,
                        fontWeight: FontWeight.w700,
                      ),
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

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, size: 17, color: context.panelMuted),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          text,
          style: TextStyle(color: context.panelMuted, fontSize: 12),
        ),
      ),
    ],
  );
}

class _LocationMapIllustration extends StatelessWidget {
  const _LocationMapIllustration();

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(22),
    child: AspectRatio(
      aspectRatio: 1.16,
      child: Stack(
        children: [
          const Positioned.fill(
            child: CustomPaint(painter: _MapIllustrationPainter()),
          ),
          Positioned(
            left: 44,
            top: 42,
            child: Icon(
              Icons.location_on,
              color: LostlyColors.found,
              size: 37,
              shadows: const [Shadow(color: Colors.white, blurRadius: 4)],
            ),
          ),
          Positioned(
            right: 45,
            bottom: 40,
            child: Icon(
              Icons.location_on,
              color: LostlyColors.lost,
              size: 37,
              shadows: const [Shadow(color: Colors.white, blurRadius: 4)],
            ),
          ),
          const Center(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Color(0x332557C5),
                shape: BoxShape.circle,
              ),
              child: SizedBox.square(
                dimension: 88,
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Padding(
                      padding: EdgeInsets.all(6),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: LostlyColors.info,
                          shape: BoxShape.circle,
                        ),
                        child: SizedBox.square(dimension: 15),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _MapIllustrationPainter extends CustomPainter {
  const _MapIllustrationPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawColor(const Color(0xFFDCE2E4), BlendMode.src);
    final block = Paint()..color = const Color(0xFFD3D9DB);
    final park = Paint()..color = const Color(0xFFD3E0D5);
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 8
      ..style = PaintingStyle.stroke;
    final thinRoad = Paint()
      ..color = Colors.white
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke;
    for (var x = 0; x < 5; x++) {
      for (var y = 0; y < 4; y++) {
        final rect = Rect.fromLTWH(
          x * size.width / 5 + 9,
          y * size.height / 4 + 8,
          size.width / 5 - 17,
          size.height / 4 - 15,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          x == 2 && y == 0 ? park : block,
        );
      }
    }
    for (var x = 1; x < 5; x++) {
      final dx = x * size.width / 5;
      canvas.drawLine(Offset(dx, 0), Offset(dx, size.height), road);
    }
    for (var y = 1; y < 4; y++) {
      final dy = y * size.height / 4;
      canvas.drawLine(Offset(0, dy), Offset(size.width, dy), road);
    }
    final river = ui.Path()
      ..moveTo(0, size.height * .52)
      ..quadraticBezierTo(
        size.width * .42,
        size.height * .43,
        size.width,
        size.height * .49,
      );
    canvas.drawPath(
      river,
      Paint()
        ..color = const Color(0xFFC1D9E1)
        ..strokeWidth = 17
        ..style = PaintingStyle.stroke,
    );
    final centerLine = ui.Path()
      ..moveTo(0, size.height * .6)
      ..quadraticBezierTo(
        size.width * .45,
        size.height * .54,
        size.width,
        size.height * .58,
      );
    canvas.drawPath(centerLine, thinRoad);
  }

  @override
  bool shouldRepaint(_MapIllustrationPainter oldDelegate) => false;
}

class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key, required this.initialCenter});

  final LatLng initialCenter;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  late LatLng _center = widget.initialCenter;
  final _map = MapController();

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const LocalizedText('Odaberite lokaciju', 'Choose a location'),
    ),
    body: Stack(
      children: [
        FlutterMap(
          mapController: _map,
          options: MapOptions(
            initialCenter: _center,
            initialZoom: 14,
            onPositionChanged: (camera, _) =>
                setState(() => _center = camera.center),
          ),
          children: [
            TileLayer(
              urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
              userAgentPackageName: 'ba.lostly.app',
            ),
            SimpleAttributionLayer.singleLink(
              text: '© OpenStreetMap contributors',
            ),
          ],
        ),
        const Center(
          child: IgnorePointer(
            child: Icon(
              Icons.location_on,
              color: LostlyColors.info,
              size: 48,
              shadows: [Shadow(color: Colors.white, blurRadius: 4)],
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: 20,
          child: SafeArea(
            child: FilledButton(
              onPressed: () => Navigator.of(context).pop(_center),
              style: FilledButton.styleFrom(
                backgroundColor: LostlyColors.signal,
                foregroundColor: LostlyColors.graphite,
                minimumSize: const Size.fromHeight(52),
              ),
              child: const LocalizedText(
                'Koristi ovu lokaciju',
                'Use this location',
              ),
            ),
          ),
        ),
      ],
    ),
  );
}
