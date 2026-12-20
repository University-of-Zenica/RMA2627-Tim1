import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

import '../app/language.dart';
import '../components/profile_surface.dart';
import '../models/item_report.dart';
import '../navigation/lostly_navigation.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'location_permission_screen.dart';
import 'profile_screen.dart';

int _nearestReportRadius(int? requestedRadius) {
  final radius = requestedRadius ?? 200;
  return [200, 500, 1000].reduce(
    (nearest, candidate) =>
        (candidate - radius).abs() < (nearest - radius).abs()
        ? candidate
        : nearest,
  );
}

class ReportItemScreen extends StatefulWidget {
  const ReportItemScreen({
    super.key,
    required this.api,
    this.initialFound = false,
    this.initialCommunityId,
    this.initialCommunityName,
    this.initialEventId,
    this.initialEventTitle,
    this.initialLocation,
    this.initialCenter,
    this.initialRadiusMeters,
  });

  final bool initialFound;
  final LostlyApiService api;
  final String? initialCommunityId;
  final String? initialCommunityName;
  final String? initialEventId;
  final String? initialEventTitle;
  final String? initialLocation;
  final LatLng? initialCenter;
  final int? initialRadiusMeters;

  @override
  State<ReportItemScreen> createState() => _ReportItemScreenState();
}

class _ReportItemScreenState extends State<ReportItemScreen> {
  static const _cityCenter = LatLng(43.8591, 18.431);
  late String _id = const Uuid().v4();
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _private = TextEditingController();
  final _place = TextEditingController();
  final _map = MapController();
  final _photos = <Uint8List>[];
  final _colors = <String>{};
  late Future<(List<String>, Map<String, String>)> _options = _loadOptions();
  var _step = 0;
  late bool _found = widget.initialFound;
  var _returnToReview = false;
  var _busy = false;
  var _locating = false;
  var _showMoreColors = false;
  late LatLng _center = widget.initialCenter ?? _cityCenter;
  late int _radius = _nearestReportRadius(widget.initialRadiusMeters);
  var _date = DateUtils.dateOnly(DateTime.now());
  String? _time;
  String? _category;
  var _chooseDestinationAgain = false;
  String? _communityId;
  String? _communityName;
  String? _eventId;
  String? _eventTitle;
  ItemReport? _published;

  String? get _draftScope => widget.initialCommunityId == null
      ? null
      : 'community_${widget.initialCommunityId}_${widget.initialEventId ?? ''}';

  @override
  void initState() {
    super.initState();
    if (widget.initialLocation != null) _place.text = widget.initialLocation!;
    _communityId = widget.initialCommunityId;
    _communityName = widget.initialCommunityName;
    _eventId = widget.initialEventId;
    _eventTitle = widget.initialEventTitle;
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialize());
  }

  Future<void> _initialize() async {
    final draft = await widget.api.getSavedReportDraft(scope: _draftScope);
    if (!mounted) return;
    if (draft != null) {
      final resume = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Text(context.tr('Sačuvani nacrt', 'Saved draft')),
          content: Text(
            context.tr(
              'Pronašli smo nacrt vaše prijave. Želite li nastaviti ili ga obrisati?',
              'We found a saved report draft. Would you like to continue or delete it?',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(context.tr('Obriši nacrt', 'Delete draft')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(context.tr('Nastavi', 'Continue')),
            ),
          ],
        ),
      );
      if (!mounted) return;
      if (resume == true) {
        _restoreDraft(draft);
        return;
      } else {
        await widget.api.clearSavedReportDraft(scope: _draftScope);
      }
    }

    if (!mounted) return;
    if (widget.initialCenter != null) {
      if (_place.text.trim().isEmpty) {
        _place.text = context.tr('Zona događaja', 'Event zone');
      }
      return;
    }
    final existingLocation = widget.api.searchLocation;
    if (existingLocation != null) {
      setState(() {
        _center = existingLocation;
        if (_place.text.trim().isEmpty) {
          _place.text = context.tr('Moja lokacija', 'My location');
        }
      });
      return;
    }
    final point = await widget.api.locate();
    if (!mounted) return;
    if (point != null) {
      setState(() {
        _center = point;
        if (_place.text.trim().isEmpty) {
          _place.text = context.tr('Moja lokacija', 'My location');
        }
      });
      return;
    }
    final selected = await LocationPermissionScreen.show(
      context,
      api: widget.api,
      initialCenter: _center,
    );
    if (!mounted || selected == null) return;
    setState(() {
      _center = selected;
      if (_place.text.trim().isEmpty) {
        _place.text = context.tr('Odabrana lokacija', 'Selected location');
      }
    });
  }

  void _restoreDraft(Map<String, dynamic> draft) {
    final photos = (draft['photos'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .map(base64Decode)
        .toList();
    final colors = (draft['colors'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .toSet();
    final center = draft['center'] as Map<String, dynamic>?;
    setState(() {
      _id = draft['id'] as String? ?? _id;
      _title.text = draft['title'] as String? ?? '';
      _description.text = draft['description'] as String? ?? '';
      _private.text = draft['privateDetail'] as String? ?? '';
      _place.text = draft['location'] as String? ?? '';
      _photos
        ..clear()
        ..addAll(photos);
      _colors
        ..clear()
        ..addAll(colors);
      _found = draft['found'] as bool? ?? _found;
      _category = draft['category'] as String?;
      _chooseDestinationAgain =
          draft['chooseDestinationAgain'] == true ||
          draft['destination'] != null;
      _communityId = draft['communityId'] as String?;
      _communityName = draft['communityName'] as String?;
      _eventId = draft['eventId'] as String?;
      _eventTitle = draft['eventTitle'] as String?;
      _step = (draft['step'] as int? ?? 0).clamp(0, 3).toInt();
      _radius = draft['radius'] as int? ?? _radius;
      _date = DateTime.tryParse(draft['date'] as String? ?? '') ?? _date;
      _time = draft['time'] as String?;
      if (center != null) {
        _center = LatLng(
          (center['latitude'] as num).toDouble(),
          (center['longitude'] as num).toDouble(),
        );
      }
    });
  }

  Future<(List<String>, Map<String, String>)> _loadOptions() async {
    final categories = widget.api.getCategories();
    final destinations = widget.api.getPublicationOptions();
    final results = await Future.wait<Object>([categories, destinations]);
    return (
      results[0] as List<String>,
      {
        for (final destination in results[1] as List<Map<String, dynamic>>)
          if (destination['communityId'] case final String id)
            id: destination['name'] as String,
      },
    );
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _private.dispose();
    _place.dispose();
    _map.dispose();
    super.dispose();
  }

  void _message(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(20, 0, 20, 88),
      ),
    );
  }

  void _advance() {
    if (_step == 1 && (_title.text.trim().isEmpty || _category == null)) {
      _message(
        context.tr(
          'Unesite naziv i odaberite kategoriju.',
          'Enter a name and select a category.',
        ),
      );
      return;
    }
    if (_step == 2 && _place.text.trim().isEmpty) {
      _message(context.tr('Unesite naziv lokacije.', 'Enter a location name.'));
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _step = _returnToReview ? 3 : _step + 1;
      _returnToReview = false;
    });
  }

  void _back() {
    if (_busy) return;
    if (_published != null || (_step == 0 && !_returnToReview)) {
      Navigator.pop(context, _published != null);
    } else {
      setState(() {
        _step = _returnToReview ? 3 : _step - 1;
        _returnToReview = false;
      });
    }
  }

  Future<void> _pickPhotos(ImageSource source) async {
    if (_busy || _photos.length >= 5) return;
    setState(() => _busy = true);
    try {
      final picker = ImagePicker();
      final files = source == ImageSource.gallery && _photos.length < 4
          ? await picker.pickMultiImage(limit: 5 - _photos.length)
          : [?await picker.pickImage(source: source)];
      for (final file in files.take(5 - _photos.length)) {
        if (await file.length() > 15 * 1024 * 1024) {
          if (mounted) {
            _message(
              context.tr(
                'Odaberite manju fotografiju.',
                'Choose a smaller photo.',
              ),
            );
          }
          continue;
        }
        final codec = await ui.instantiateImageCodecWithSize(
          await ui.ImmutableBuffer.fromUint8List(await file.readAsBytes()),
          getTargetSize: (width, height) => width >= height
              ? ui.TargetImageSize(width: width.clamp(1, 256))
              : ui.TargetImageSize(height: height.clamp(1, 256)),
        );
        try {
          final frame = await codec.getNextFrame();
          try {
            final data = await frame.image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            if (mounted && data != null) {
              setState(
                () => _photos.add(
                  data.buffer.asUint8List(
                    data.offsetInBytes,
                    data.lengthInBytes,
                  ),
                ),
              );
            }
          } finally {
            frame.image.dispose();
          }
        } finally {
          codec.dispose();
        }
      }
    } on Exception {
      if (mounted) {
        _message(
          context.tr(
            'Fotografija se ne može otvoriti.',
            'Could not open the photo.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useLocation() async {
    setState(() => _locating = true);
    try {
      var point = await widget.api.locate(requestPermission: true);
      if (point == null && mounted) {
        point = await LocationPermissionScreen.show(
          context,
          api: widget.api,
          initialCenter: _center,
        );
      }
      if (!mounted || _step != 2) return;
      if (point == null) {
        _message(
          context.tr(
            'Lokacija nije dostupna. Provjerite dozvolu za ovu stranicu ili ručno pomjerite pin.',
            'Location is unavailable. Check this site’s location permission or move the pin manually.',
          ),
        );
        return;
      }
      final selectedPoint = point;
      _map.move(selectedPoint, 16);
      setState(() {
        _center = selectedPoint;
        if (_place.text.trim().isEmpty) {
          _place.text = context.tr('Moja lokacija', 'My location');
        }
      });
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _editLocation() async {
    var name = _place.text;
    var radius = _radius;
    final selection = await showDialog<(String, int)>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Uredi lokaciju', 'Edit location')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: name,
              onChanged: (value) => name = value,
              maxLength: 180,
              decoration: InputDecoration(
                labelText: context.tr('Naziv lokacije', 'Location name'),
                hintText: context.tr('Ulica, grad', 'Street, city'),
              ),
            ),
            DropdownButtonFormField<int>(
              initialValue: radius,
              decoration: InputDecoration(
                labelText: context.tr('Područje', 'Area'),
              ),
              items: [
                for (final value in [200, 500, 1000])
                  DropdownMenuItem(value: value, child: Text('$value m')),
              ],
              onChanged: (value) {
                if (value != null) radius = value;
              },
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(context.tr('Odustani', 'Cancel')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (name.trim(), radius)),
            child: Text(context.tr('Sačuvaj', 'Save')),
          ),
        ],
      ),
    );
    if (selection != null && mounted) {
      setState(() {
        _place.text = selection.$1;
        _radius = selection.$2;
      });
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
      initialDate: _date,
    );
    if (mounted && picked != null) setState(() => _date = picked);
  }

  String _clock(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  Future<void> _pickTime() async {
    final parts = _time?.split(':');
    final initial = parts?.length == 2
        ? TimeOfDay(hour: int.parse(parts![0]), minute: int.parse(parts[1]))
        : TimeOfDay.now();
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (mounted && picked != null) setState(() => _time = _clock(picked));
  }

  Future<void> _publish() async {
    if (_chooseDestinationAgain) {
      setState(() {
        _step = 1;
        _returnToReview = true;
      });
      _message(
        context.tr('Odaberite gdje ćete objaviti.', 'Choose where to publish.'),
      );
      return;
    }
    var retry = false;
    var exit = false;
    setState(() => _busy = true);
    try {
      final report = await widget.api.publishReport({
        'id': _id,
        'title': _title.text.trim(),
        'type': _found ? 'FOUND' : 'LOST',
        'category': _category,
        'description': _description.text.trim(),
        'privateDetail': _private.text.trim(),
        'colors': _colors.toList(),
        'communityId': _communityId,
        'communityEventId': _eventId,
        'location': _place.text.trim(),
        'latitude': _center.latitude,
        'longitude': _center.longitude,
        'radius': _radius,
        'occurredOn': _date.toIso8601String().split('T').first,
        'occurredTime': _time,
        'photos': _photos.map(base64Encode).toList(),
      });
      await widget.api.clearSavedReportDraft(scope: _draftScope);
      if (mounted) setState(() => _published = report);
    } on LostlyNetworkException {
      await widget.api.saveReportDraft(_currentDraft(), scope: _draftScope);
      if (!mounted) return;
      final action = await showDialog<String>(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.cloud_off, color: Theme.of(context).colorScheme.error),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  context.tr('Prijava nije objavljena', 'Report not published'),
                ),
              ),
            ],
          ),
          content: Text(
            context.tr(
              'Prijavu nismo mogli poslati. Sačuvana je kao nacrt na ovom uređaju.',
              'We could not send your report. It was saved as a draft on this device.',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'exit'),
              child: Text(
                context.tr('Sačuvaj nacrt i izađi', 'Save draft and exit'),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: LostlyColors.signal,
                foregroundColor: LostlyColors.graphite,
              ),
              onPressed: () => Navigator.pop(context, 'retry'),
              child: Text(context.tr('Pokušaj ponovo', 'Try again')),
            ),
          ],
        ),
      );
      retry = action == 'retry';
      exit = action == 'exit';
    } on LostlyApiException catch (error) {
      if (mounted) _message(error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (!mounted) return;
    if (retry) {
      await _publish();
    } else if (exit) {
      Navigator.of(context).pop();
    }
  }

  Map<String, Object?> _currentDraft() => {
    'id': _id,
    'title': _title.text,
    'description': _description.text,
    'privateDetail': _private.text,
    'location': _place.text,
    'photos': _photos.map(base64Encode).toList(),
    'colors': _colors.toList(),
    'found': _found,
    'category': _category,
    'chooseDestinationAgain': _chooseDestinationAgain,
    'communityId': _communityId,
    'communityName': _communityName,
    'eventId': _eventId,
    'eventTitle': _eventTitle,
    'latitude': _center.latitude,
    'longitude': _center.longitude,
    'center': {'latitude': _center.latitude, 'longitude': _center.longitude},
    'radius': _radius,
    'date': _date.toIso8601String(),
    'time': _time,
    'step': _step,
  };

  String get _dateLabel {
    final now = DateTime.now();
    if (DateUtils.isSameDay(_date, now)) return context.tr('Danas', 'Today');
    if (DateUtils.isSameDay(
      _date,
      DateTime(now.year, now.month, now.day - 1),
    )) {
      return context.tr('Jučer', 'Yesterday');
    }
    return MaterialLocalizations.of(context).formatCompactDate(_date);
  }

  String get _dateAndTime => [
    _dateLabel,
    if (_time == 'morning')
      context.tr('ujutro', 'morning')
    else if (_time case final time?)
      context.tr('oko $time', 'around $time'),
  ].join(', ');

  Text _heading(String text, {double size = 33, Color? color}) => Text(
    text,
    style: TextStyle(
      fontFamily: 'Barlow Condensed',
      fontWeight: FontWeight.w900,
      fontSize: size,
      height: 1.05,
      color: color,
    ),
  );

  Text _label(String text) => Text(
    text,
    style: TextStyle(
      color: context.panelMuted,
      fontSize: 15,
      fontWeight: FontWeight.w700,
    ),
  );

  InputDecoration _input({String? hint, Widget? icon}) => InputDecoration(
    hintText: hint,
    prefixIcon: icon,
    counterText: '',
    filled: true,
    fillColor: context.panelColor,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(
        color: context.isDark
            ? Theme.of(context).colorScheme.outline
            : const Color(0xFFCDD2D6),
      ),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: context.panelText, width: 2),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (_published case final report?) {
      return PopScope<bool>(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _back();
        },
        child: _success(report),
      );
    }
    final titles = [
      context.tr('Prijavi predmet', 'Report an item'),
      context.tr('Opišite predmet', 'Describe the item'),
      context.tr('Gdje i kada', 'Where and when'),
      context.tr('Pregled', 'Review'),
    ];
    return PopScope<void>(
      canPop: !_busy && _step == 0 && !_returnToReview,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && (_step > 0 || _returnToReview)) _back();
      },
      child: Scaffold(
        backgroundColor: context.pageCanvas,
        appBar: AppBar(
          backgroundColor: context.pageCanvas,
          leading: IconButton(
            onPressed: _busy ? null : _back,
            icon: Icon(
              _step == 0 && !_returnToReview ? Icons.close : Icons.arrow_back,
            ),
            tooltip: _step == 0 && !_returnToReview
                ? context.tr('Zatvori', 'Close')
                : context.tr('Nazad', 'Back'),
          ),
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                titles[_step],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                context.tr('Korak ${_step + 1} od 4', 'Step ${_step + 1} of 4'),
                style: TextStyle(fontSize: 13, color: context.panelMuted),
              ),
            ],
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 10),
                    child: Row(
                      spacing: 6,
                      children: [
                        for (var i = 0; i < 4; i++)
                          Expanded(
                            child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                color: i <= _step
                                    ? context.panelText
                                    : const Color(0xFFC9CFD5),
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(_step),
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                      children: switch (_step) {
                        0 => _typeAndPhotos(),
                        1 => _describe(),
                        2 => _whereAndWhen(),
                        _ => _review(),
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                    child: FilledButton(
                      onPressed: _busy
                          ? null
                          : _step == 3
                          ? _publish
                          : _advance,
                      style: profileButtonStyle(
                        background: LostlyColors.signal,
                      ),
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text(
                              _step == 3
                                  ? context.tr(
                                      'Objavi prijavu',
                                      'Publish report',
                                    )
                                  : context.tr('Nastavi', 'Continue'),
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

  Widget _badge(bool found) => Container(
    decoration: BoxDecoration(
      color: found ? LostlyColors.found : LostlyColors.lost,
      borderRadius: BorderRadius.circular(6),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    child: Text(
      found
          ? context.tr('PRONAĐENO', 'FOUND')
          : context.tr('IZGUBLJENO', 'LOST'),
      style: const TextStyle(
        color: Colors.white,
        fontFamily: 'Barlow Condensed',
        fontWeight: FontWeight.w800,
        letterSpacing: .7,
      ),
    ),
  );

  Widget _type(bool found) {
    final selected = found == _found;
    return ProfileSurface(
      child: InkWell(
        onTap: () => setState(() => _found = found),
        child: Container(
          constraints: const BoxConstraints(minHeight: 126),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: selected
                ? Border.all(color: context.panelText, width: 2)
                : null,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _badge(found),
                  Icon(
                    selected
                        ? Icons.check_circle
                        : Icons.radio_button_unchecked,
                    size: 24,
                    color: selected
                        ? context.panelText
                        : const Color(0xFFB4BCC3),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Text(
                found
                    ? context.tr('Pronašao/la sam nešto', 'I found something')
                    : context.tr('Izgubio/la sam nešto', 'I lost something'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _photoButton(
    IconData icon,
    String label,
    ImageSource source,
  ) => OutlinedButton(
    onPressed: _busy ? null : () => _pickPhotos(source),
    style: OutlinedButton.styleFrom(
      foregroundColor: context.panelText,
      backgroundColor: context.panelColor,
      padding: const EdgeInsets.all(4),
      side: const BorderSide(color: Color(0xFFCDD2D6)),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [Icon(icon, size: 25), const SizedBox(height: 8), Text(label)],
    ),
  );

  List<Widget> _typeAndPhotos() => [
    _heading(context.tr('Šta se desilo?', 'What happened?')),
    const SizedBox(height: 16),
    Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 12,
      children: [
        Expanded(child: _type(false)),
        Expanded(child: _type(true)),
      ],
    ),
    const SizedBox(height: 32),
    Row(
      children: [
        Expanded(
          child: _heading(context.tr('Fotografije', 'Photos'), size: 26),
        ),
        Text(context.tr('${_photos.length} od 5', '${_photos.length} of 5')),
      ],
    ),
    const SizedBox(height: 14),
    Text(
      context.tr(
        'Jasna fotografija znatno poboljšava poklapanje. Prekrijte lične podatke, npr. broj lične karte ili kartice.',
        'A clear photo helps find matches. Cover personal details such as ID or card numbers.',
      ),
      style: TextStyle(color: context.panelMuted, fontSize: 14),
    ),
    const SizedBox(height: 18),
    GridView.count(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisCount: 3,
      crossAxisSpacing: 10,
      mainAxisSpacing: 10,
      children: [
        for (final (i, bytes) in _photos.indexed)
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.memory(bytes, fit: BoxFit.cover),
                Positioned(
                  top: 0,
                  right: 0,
                  child: IconButton.filled(
                    onPressed: _busy
                        ? null
                        : () => setState(() => _photos.removeAt(i)),
                    style: IconButton.styleFrom(
                      backgroundColor: LostlyColors.graphite,
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.close),
                    tooltip: context.tr('Ukloni fotografiju', 'Remove photo'),
                  ),
                ),
                if (i == 0)
                  Positioned(
                    left: 6,
                    bottom: 6,
                    child: DecoratedBox(
                      decoration: const ShapeDecoration(
                        color: Color(0xFFE0E3E5),
                        shape: StadiumBorder(),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        child: Text(
                          context.tr('Naslovna', 'Cover'),
                          style: const TextStyle(
                            color: profileMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        if (_photos.length < 5) ...[
          _photoButton(
            Icons.camera_alt_outlined,
            context.tr('Kamera', 'Camera'),
            ImageSource.camera,
          ),
          _photoButton(
            Icons.photo_library_outlined,
            context.tr('Galerija', 'Gallery'),
            ImageSource.gallery,
          ),
        ],
      ],
    ),
  ];

  List<Widget> _describe() => [
    _label(context.tr('Šta je to?', 'What is it?')),
    const SizedBox(height: 8),
    TextField(
      controller: _title,
      maxLength: 180,
      decoration: _input(
        hint: context.tr(
          'Npr. crni kožni novčanik',
          'e.g. black leather wallet',
        ),
      ),
    ),
    const SizedBox(height: 16),
    FutureBuilder(
      future: _options,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TextButton(
            onPressed: () {
              final next = _loadOptions();
              setState(() {
                _options = next;
              });
            },
            child: Text(
              context.tr(
                'Pokušaj ponovo učitati opcije',
                'Retry loading options',
              ),
            ),
          );
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final (categories, destinations) = snapshot.data!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label(context.tr('Kategorija', 'Category')),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _category,
              isExpanded: true,
              decoration: _input(icon: const Icon(Icons.category_outlined)),
              hint: Text(
                context.tr('Odaberite kategoriju', 'Select a category'),
              ),
              items: [
                for (final value in categories)
                  DropdownMenuItem(
                    value: value,
                    child: Text(context.categoryLabel(value)),
                  ),
              ],
              onChanged: (value) => setState(() => _category = value),
            ),
            const SizedBox(height: 16),
            _label(context.tr('Boja · do 3 boje', 'Color · up to 3')),
            const SizedBox(height: 8),
            Wrap(
              spacing: 7,
              runSpacing: 7,
              children: [
                for (final (key, bs, en, color)
                    in LostlyColors.itemPalette.take(
                      _showMoreColors ? LostlyColors.itemPalette.length : 6,
                    ))
                  Semantics(
                    selected: _colors.contains(key),
                    child: IconButton(
                      tooltip: context.tr(bs, en),
                      iconSize: 20,
                      style: IconButton.styleFrom(
                        backgroundColor: color,
                        side: BorderSide(
                          color: _colors.contains(key)
                              ? context.panelText
                              : const Color(0xFFCDD2D6),
                          width: _colors.contains(key) ? 2 : 1,
                        ),
                      ),
                      onPressed: () {
                        if (!_colors.contains(key) && _colors.length == 3) {
                          _message(
                            context.tr(
                              'Odaberite najviše 3 boje.',
                              'Select up to 3 colors.',
                            ),
                          );
                        } else {
                          setState(() {
                            if (!_colors.remove(key)) _colors.add(key);
                          });
                        }
                      },
                      icon: Icon(
                        Icons.check,
                        color: !_colors.contains(key)
                            ? Colors.transparent
                            : key == 'white'
                            ? LostlyColors.graphite
                            : Colors.white,
                      ),
                    ),
                  ),
                IconButton.outlined(
                  onPressed: () =>
                      setState(() => _showMoreColors = !_showMoreColors),
                  icon: const Icon(Icons.more_horiz),
                  tooltip: context.tr('Još boja', 'More colors'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _label(context.tr('Opis', 'Description')),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              maxLength: 500,
              minLines: 3,
              maxLines: 5,
              decoration: _input(
                hint: context.tr(
                  'Marka, oznake, šta je bilo unutra',
                  'Brand, markings, what was inside',
                ),
              ),
            ),
            ValueListenableBuilder(
              valueListenable: _description,
              builder: (context, value, _) => Align(
                alignment: Alignment.centerRight,
                child: Text('${value.text.characters.length} / 500'),
              ),
            ),
            const SizedBox(height: 14),
            _label(context.tr('🔒  Privatni detalj', '🔒  Private detail')),
            const SizedBox(height: 8),
            TextField(
              controller: _private,
              maxLength: 500,
              decoration: _input(),
            ),
            const SizedBox(height: 8),
            Text(
              context.tr(
                'Vidite ga samo vi. Pomoću njega provjerite da li je zahtjev iskren.',
                'Only you can see this. Use it to verify a claim.',
              ),
              style: TextStyle(color: context.panelMuted),
            ),
            const SizedBox(height: 16),
            _label(context.tr('Objavi u', 'Publish to')),
            const SizedBox(height: 8),
            if (widget.initialCommunityId != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.groups_outlined),
                title: Text(
                  _communityName ?? context.tr('Zajednica', 'Community'),
                ),
                subtitle: _eventTitle == null ? null : Text(_eventTitle!),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _chooseDestinationAgain
                    ? null
                    : _communityId == null
                    ? ''
                    : destinations.containsKey(_communityId)
                    ? _communityId
                    : null,
                isExpanded: true,
                decoration: _input(
                  icon: const Icon(
                    Icons.groups_outlined,
                    color: Color(0xFF2554BA),
                  ),
                ),
                hint: Text(
                  context.tr('Odaberite odredište', 'Choose a destination'),
                ),
                items: [
                  DropdownMenuItem(
                    value: '',
                    child: Text(context.tr('Javna objava', 'Public feed')),
                  ),
                  for (final destination in destinations.entries)
                    DropdownMenuItem(
                      value: destination.key,
                      child: Text(
                        destination.value,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (value) => setState(() {
                  _communityId = value == '' ? null : value;
                  _communityName = destinations[value];
                  _chooseDestinationAgain = false;
                }),
              ),
          ],
        );
      },
    ),
  ];

  Widget _choice(
    String label,
    bool selected,
    VoidCallback action, {
    IconData? icon,
  }) => OutlinedButton(
    onPressed: action,
    style: OutlinedButton.styleFrom(
      backgroundColor: selected ? context.panelText : context.panelColor,
      foregroundColor: selected ? context.pageCanvas : context.panelText,
      minimumSize: const Size(0, 42),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      side: BorderSide(
        color: selected ? context.panelText : const Color(0xFFCDD2D6),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 6,
      children: [if (icon != null) Icon(icon, size: 17), Text(label)],
    ),
  );

  List<Widget> _whereAndWhen() {
    final today = DateTime.now();
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final pinColor = _found ? LostlyColors.found : LostlyColors.lost;
    return [
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: AspectRatio(
          aspectRatio: 1.06,
          child: Stack(
            fit: StackFit.expand,
            children: [
              FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCenter: _center,
                  backgroundColor: context.panelColor,
                  initialZoom: 15,
                  minZoom: 3,
                  maxZoom: 19,
                  onPositionChanged: (camera, _) =>
                      setState(() => _center = camera.center),
                  interactionOptions: const InteractionOptions(
                    flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                  ),
                ),
                children: [
                  TileLayer(
                    urlTemplate: const String.fromEnvironment(
                      'MAP_TILE_URL',
                      defaultValue:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    ),
                    userAgentPackageName: 'ba.lostly.app',
                    tileBuilder: context.isDark
                        ? (_, tile, _) => ColorFiltered(
                            colorFilter: const ColorFilter.matrix([
                              -.64,
                              0,
                              0,
                              0,
                              185,
                              0,
                              -.64,
                              0,
                              0,
                              191,
                              0,
                              0,
                              -.64,
                              0,
                              201,
                              0,
                              0,
                              0,
                              1,
                              0,
                            ]),
                            child: tile,
                          )
                        : null,
                  ),
                  CircleLayer(
                    circles: [
                      CircleMarker(
                        point: _center,
                        radius: _radius.toDouble(),
                        useRadiusInMeter: true,
                        color: pinColor.withValues(alpha: .22),
                      ),
                    ],
                  ),
                  SimpleAttributionLayer.singleLink(
                    text: '© OpenStreetMap contributors',
                  ),
                ],
              ),
              Center(
                child: IgnorePointer(
                  child: Transform.translate(
                    offset: const Offset(0, -20),
                    child: Icon(
                      Icons.location_on,
                      color: pinColor,
                      size: 56,
                      shadows: const [
                        Shadow(color: Colors.white, blurRadius: 4),
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Material(
                    shape: const StadiumBorder(),
                    color: context.panelColor,
                    elevation: 2,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      child: Text(
                        context.tr(
                          'Pomjerite mapu da pomjerite pin',
                          'Move the map to move the pin',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 12,
                left: 12,
                child: FilledButton.icon(
                  onPressed: _locating ? null : _useLocation,
                  style: FilledButton.styleFrom(
                    backgroundColor: context.panelColor,
                    foregroundColor: context.panelText,
                  ),
                  icon: const Icon(Icons.my_location),
                  label: Text(
                    context.tr('Koristi moju lokaciju', 'Use my location'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.location_on_outlined),
        title: Text(
          _place.text.isEmpty
              ? context.tr('Unesite naziv lokacije', 'Enter a location name')
              : _place.text,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Text(context.tr('Područje od $_radius m', '$_radius m area')),
        trailing: TextButton(
          onPressed: _editLocation,
          child: Text(context.tr('Uredi', 'Edit')),
        ),
      ),
      const Divider(height: 26),
      _label(
        _found
            ? context.tr('Kada ste ga pronašli?', 'When did you find it?')
            : context.tr('Kada ste ga izgubili?', 'When did you lose it?'),
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          _choice(
            context.tr('Danas', 'Today'),
            DateUtils.isSameDay(_date, today),
            () => setState(() => _date = DateUtils.dateOnly(today)),
          ),
          _choice(
            context.tr('Jučer', 'Yesterday'),
            DateUtils.isSameDay(_date, yesterday),
            () => setState(() => _date = yesterday),
          ),
          _choice(
            !DateUtils.isSameDay(_date, today) &&
                    !DateUtils.isSameDay(_date, yesterday)
                ? _dateLabel
                : context.tr('Odaberi datum', 'Pick a date'),
            !DateUtils.isSameDay(_date, today) &&
                !DateUtils.isSameDay(_date, yesterday),
            _pickDate,
            icon: Icons.calendar_month_outlined,
          ),
        ],
      ),
      const SizedBox(height: 14),
      _label(context.tr('Otprilike u koliko sati?', 'Around what time?')),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          _choice(
            context.tr('Ujutro', 'Morning'),
            _time == 'morning',
            () => setState(() => _time = 'morning'),
          ),
          _choice(
            _time == null || _time == 'morning'
                ? context.tr('Odaberi vrijeme', 'Pick a time')
                : context.tr('Oko $_time', 'Around $_time'),
            _time != null && _time != 'morning',
            _pickTime,
          ),
          _choice(
            context.tr('Nisam siguran/na', 'Not sure'),
            _time == null,
            () => setState(() => _time = null),
          ),
        ],
      ),
    ];
  }

  Widget _reviewRow(
    IconData icon,
    String title,
    int step, {
    String? subtitle,
  }) => ListTile(
    leading: Icon(icon, color: context.panelMuted),
    title: Text(title),
    subtitle: subtitle == null ? null : Text(subtitle),
    trailing: TextButton(
      onPressed: _busy
          ? null
          : () {
              setState(() {
                _step = step;
                _returnToReview = true;
              });
            },
      child: Text(context.tr('Uredi', 'Edit')),
    ),
  );

  List<Widget> _review() => [
    _heading(context.tr('Provjerite privjesnicu', 'Check your tag')),
    const SizedBox(height: 8),
    Text(
      context.tr(
        'Ovako će drugi vidjeti vašu prijavu.',
        'This is how others will see your report.',
      ),
      style: TextStyle(color: context.panelMuted),
    ),
    const SizedBox(height: 18),
    ProfileSurface(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox.square(
                    dimension: 78,
                    child: _photos.isEmpty
                        ? const ColoredBox(
                            color: LostlyColors.graphite,
                            child: Icon(
                              Icons.inventory_2_outlined,
                              color: Colors.white,
                            ),
                          )
                        : Image.memory(_photos.first, fit: BoxFit.cover),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          _badge(_found),
                          Text(
                            _dateAndTime,
                            style: TextStyle(color: context.panelMuted),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _title.text.trim(),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        _place.text.trim(),
                        style: TextStyle(color: context.panelMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (_description.text.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(
                _description.text.trim(),
                style: TextStyle(color: context.panelMuted),
              ),
            ],
            const Divider(height: 25),
            Row(
              spacing: 10,
              children: [
                Icon(Icons.tag, color: context.panelMuted, size: 18),
                Expanded(
                  child: Text(
                    context.tr(
                      'Šifra se dodjeljuje pri objavi',
                      'Code assigned on publication',
                    ),
                    style: const TextStyle(
                      fontFamily: 'Barlow Condensed',
                      fontWeight: FontWeight.w700,
                      letterSpacing: .6,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
    const SizedBox(height: 16),
    ProfileSurface(
      child: Column(
        children: [
          _reviewRow(
            Icons.photo_library_outlined,
            context.tr(
              _photos.length == 1
                  ? '1 fotografija'
                  : '${_photos.length} fotografija',
              _photos.length == 1 ? '1 photo' : '${_photos.length} photos',
            ),
            0,
          ),
          const Divider(height: 1, indent: 16),
          _reviewRow(
            Icons.lock_outline,
            _private.text.trim().isEmpty
                ? context.tr('Bez privatnog detalja', 'No private detail')
                : context.tr('Privatni detalj dodan', 'Private detail added'),
            1,
            subtitle: _private.text.trim().isEmpty
                ? null
                : context.tr('Vidljiv samo vama', 'Visible only to you'),
          ),
          const Divider(height: 1, indent: 16),
          _reviewRow(
            Icons.groups_outlined,
            _communityId != null
                ? _communityName ??
                      context.tr('Objava u zajednici', 'Community post')
                : context.tr('Javna objava', 'Public feed'),
            1,
            subtitle: _eventTitle,
          ),
          const Divider(height: 1, indent: 16),
          _reviewRow(
            Icons.location_on_outlined,
            context.tr(
              'Prikazano kao područje, ne tačka',
              'Displayed as an area, not a point',
            ),
            2,
            subtitle: context.tr(
              '$_radius m oko pina',
              '$_radius m around the pin',
            ),
          ),
        ],
      ),
    ),
  ];

  Widget _success(ItemReport report) => Scaffold(
    backgroundColor: LostlyColors.graphite,
    appBar: AppBar(
      backgroundColor: LostlyColors.graphite,
      foregroundColor: Colors.white,
      leading: IconButton(
        icon: const Icon(Icons.close),
        onPressed: _back,
        tooltip: context.tr('Zatvori', 'Close'),
      ),
    ),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 22),
            children: [
              Center(
                child: Container(
                  height: 48,
                  width: 2,
                  color: const Color(0xFF50565E),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 22),
                child: Transform.rotate(
                  angle: -.045,
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: context.panelColor,
                      borderRadius: BorderRadius.circular(22),
                      border: context.isDark
                          ? Border.all(color: context.panelOutline)
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Center(
                          child: Icon(
                            Icons.circle,
                            size: 19,
                            color: LostlyColors.graphite,
                          ),
                        ),
                        const SizedBox(height: 18),
                        if (_photos.isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Image.memory(
                                _photos.first,
                                height: 120,
                                width: double.infinity,
                                fit: BoxFit.cover,
                              ),
                            ),
                          ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            _badge(_found),
                            Text(
                              _dateAndTime,
                              style: TextStyle(color: context.panelMuted),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _heading(
                          report.title,
                          size: 26,
                          color: context.panelText,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          _place.text.trim(),
                          style: TextStyle(color: context.panelMuted),
                        ),
                        Divider(height: 22, color: context.panelOutline),
                        Center(
                          child: _heading(
                            report.code,
                            size: 24,
                            color: context.panelText,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 76),
              _heading(
                context.tr('Prijava je objavljena', 'Report published'),
                size: 39,
                color: Colors.white,
              ),
              const SizedBox(height: 12),
              Text(
                context.tr(
                  'Već je poredimo s prijavama u blizini. Javit ćemo vam čim se pojavi novo poklapanje.',
                  'We’re comparing it with nearby reports. We’ll let you know when a match appears.',
                ),
                style: const TextStyle(
                  color: Color(0xFFB7BEC6),
                  fontSize: 16,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute(
                    builder: (_) => MyReportScreen(
                      report: report,
                      apiService: widget.api,
                      showMatchesOnOpen: report.matchCount > 0,
                    ),
                  ),
                ),
                icon: Icon(
                  report.matchCount > 0
                      ? Icons.join_inner
                      : Icons.receipt_long_outlined,
                ),
                style: profileButtonStyle(background: LostlyColors.signal),
                label: Text(
                  report.matchCount == 0
                      ? context.tr('Pogledaj prijavu', 'View report')
                      : context.tr(
                          'Pogledaj moguća poklapanja (${report.matchCount})',
                          'View possible matches (${report.matchCount})',
                        ),
                ),
              ),
              const SizedBox(height: 12),
              const ReportSuccessHomeAction(foregroundColor: Colors.white),
            ],
          ),
        ),
      ),
    ),
  );
}
