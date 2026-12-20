import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';

import '../app/language.dart';
import '../components/report_photo.dart';
import '../models/item_report.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'incident_receipt.dart';
import '../app/messages.dart';

enum IncidentKind {
  theft(
    'POTENTIAL_THEFT',
    Icons.gpp_maybe_outlined,
    'Sumnja na krađu',
    'Suspected theft',
    'Predmet je možda ukraden ili ga nudi pogrešna osoba',
    'The item may be stolen or offered by the wrong person',
  ),
  abuse(
    'ABUSE',
    Icons.report_gmailerrorred,
    'Zloupotreba',
    'Abuse',
    'Uznemiravanje, prijetnje ili nedolično ponašanje',
    'Harassment, threats, or inappropriate behaviour',
  ),
  fake(
    'FAKE_LISTING',
    Icons.block,
    'Lažna objava',
    'Fake listing',
    'Predmet ne postoji, prevara ili reklama',
    'The item does not exist, is a scam, or is an advert',
  ),
  ownership(
    'OWNERSHIP_DISPUTE',
    Icons.balance,
    'Spor oko vlasništva',
    'Ownership dispute',
    'Više osoba tvrdi da je predmet njihov',
    'Multiple people claim to own the item',
  );

  const IncidentKind(
    this.code,
    this.icon,
    this.bs,
    this.en,
    this.hintBs,
    this.hintEn,
  );
  final String code, bs, en, hintBs, hintEn;
  final IconData icon;
  String label(BuildContext context) => context.tr(bs, en);
}

Color incidentTint(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFF542B26)
    : LostlyColors.lostSoft;
Color incidentInk(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFFB4A4)
    : const Color(0xFFA82C14);

Widget incidentCard(BuildContext context, Widget child, {double radius = 17}) {
  return Container(
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainer,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: const [
        BoxShadow(
          color: Color(0x17000000),
          blurRadius: 9,
          offset: Offset(0, 3),
        ),
      ],
    ),
    child: Material(
      type: MaterialType.transparency,
      borderRadius: BorderRadius.circular(radius),
      child: child,
    ),
  );
}

Widget incidentIcon(BuildContext context, IconData icon, {double size = 44}) =>
    Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: incidentTint(context),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(icon, color: incidentInk(context)),
    );

Widget incidentNotice(
  BuildContext context,
  IconData icon,
  String text, {
  bool warning = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  final color = warning ? incidentInk(context) : scheme.onSurfaceVariant;
  return Container(
    decoration: BoxDecoration(
      color: warning ? incidentTint(context) : scheme.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
    ),
    padding: const EdgeInsets.all(16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: color, size: 19),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            text,
            style: TextStyle(color: color, fontSize: 14, height: 1.4),
          ),
        ),
      ],
    ),
  );
}

class IncidentDashes extends CustomPainter {
  const IncidentDashes(this.color, {this.rounded = false});
  final Color color;
  final bool rounded;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path();
    if (rounded) {
      path.addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(1),
          const Radius.circular(12),
        ),
      );
    } else {
      path.moveTo(0, size.height / 2);
      path.lineTo(size.width, size.height / 2);
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (var start = 0.0; start < metric.length; start += 5) {
        canvas.drawPath(
          metric.extractPath(start, math.min(start + 3, metric.length)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(IncidentDashes oldDelegate) =>
      color != oldDelegate.color || rounded != oldDelegate.rounded;
}

String incidentDate(
  BuildContext context,
  DateTime date, {
  bool relative = false,
}) {
  final local = date.toLocal();
  final formats = MaterialLocalizations.of(context);
  final day = relative && DateUtils.isSameDay(local, DateTime.now())
      ? context.tr('Danas', 'Today')
      : formats.formatCompactDate(local);
  return '$day, ${formats.formatTimeOfDay(TimeOfDay.fromDateTime(local), alwaysUse24HourFormat: true)}';
}

Future<IncidentKind?> _pickKind(BuildContext context, ItemReport report) =>
    showModalBottomSheet<IncidentKind>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        return SafeArea(
          top: false,
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * .73,
            child: Column(
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                    children: [
                      Text(
                        context.tr('Prijavi problem', 'Report a problem'),
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontSize: 28,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.tr(
                          'Šta nije u redu s objavom ${report.code}?',
                          'What is wrong with listing ${report.code}?',
                        ),
                        style: TextStyle(
                          fontSize: 15,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 18),
                      for (final kind in IncidentKind.values)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Material(
                            borderRadius: BorderRadius.circular(17),
                            color: theme.brightness == Brightness.dark
                                ? scheme.surfaceContainerHigh
                                : LostlyColors.tagStock,
                            child: ListTile(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(17),
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              leading: incidentIcon(context, kind.icon),
                              title: Text(
                                kind.label(context),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                context.tr(kind.hintBs, kind.hintEn),
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 13,
                                ),
                              ),
                              trailing: Icon(
                                Icons.chevron_right,
                                color: scheme.onSurfaceVariant,
                              ),
                              onTap: () => Navigator.pop(context, kind),
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      incidentNotice(
                        context,
                        Icons.lock_outline,
                        context.tr(
                          'Prijavu vidi samo administrator. Druga strana ne saznaje ko je prijavio.',
                          'Only an administrator sees the report. The other party does not learn who reported it.',
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Center(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const LocalizedText(
                        'Odustani',
                        'Cancel',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

Future<bool?> reportProblem(
  BuildContext context,
  LostlyApiService api,
  ItemReport report,
) async {
  final kind = await _pickKind(context, report);
  if (kind == null || !context.mounted) return null;
  return context.open<bool>(_IncidentForm(api, report, kind));
}

class _IncidentForm extends StatefulWidget {
  const _IncidentForm(this.api, this.report, this.kind);
  final LostlyApiService api;
  final ItemReport report;
  final IncidentKind kind;

  @override
  State<_IncidentForm> createState() => _IncidentFormState();
}

class _IncidentFormState extends State<_IncidentForm> {
  late var kind = widget.kind;
  late var location = widget.report.location ?? '';
  late var latitude = widget.report.latitude;
  late var longitude = widget.report.longitude;
  var occurred = DateTime.now();
  var description = '';
  final photos = <String>[];
  final id = const Uuid().v4();
  var sending = false;
  var picking = false;

  void _message(String bs, String en) =>
      context.showMessage(context.tr(bs, en));

  Future<void> _addPhoto() async {
    setState(() => picking = true);
    try {
      final photo = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 75,
      );
      if (photo == null || !mounted) return;
      if (await photo.length() > 412500) {
        if (mounted) {
          _message('Fotografija je prevelika.', 'The photo is too large.');
        }
        return;
      }
      final bytes = await photo.readAsBytes();
      final header = latin1.decode(bytes.take(12).toList());
      if (header.length < 12 ||
          !(header.startsWith('\x89PNG\r\n\x1a\n') ||
              header.startsWith('\xff\xd8\xff') ||
              header.startsWith('GIF87a') ||
              header.startsWith('GIF89a') ||
              header.startsWith('BM') ||
              (header.startsWith('RIFF') && header.endsWith('WEBP')))) {
        if (mounted) {
          _message(
            'Format fotografije nije podržan.',
            'Unsupported photo format.',
          );
        }
        return;
      }
      final encoded = base64Encode(bytes);
      if (mounted) setState(() => photos.add(encoded));
    } catch (_) {
      if (mounted) {
        _message('Fotografiju nije moguće dodati.', 'Could not add the photo.');
      }
    } finally {
      if (mounted) setState(() => picking = false);
    }
  }

  Future<void> _changeLocation() async {
    var draft = location;
    final value = await showDialog<Object>(
      context: context,
      builder: (context) => AlertDialog(
        title: const LocalizedText('Lokacija', 'Location'),
        content: TextFormField(
          initialValue: draft,
          autofocus: true,
          maxLength: 250,
          onChanged: (value) => draft = value,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, null),
            child: const LocalizedText('Odustani', 'Cancel'),
          ),
          if (widget.api.preferences.value.locationMode == 'while_using')
            TextButton(
              onPressed: () => Navigator.pop(context, const _UseGps()),
              child: const LocalizedText('Koristi GPS', 'Use GPS'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context, draft.trim()),
            child: const LocalizedText('Spremi', 'Save'),
          ),
        ],
      ),
    );
    if (value is _UseGps) {
      final point = await widget.api.locate(requestPermission: true);
      if (!mounted) return;
      if (point == null) {
        _message('GPS lokacija nije dostupna.', 'GPS location is unavailable.');
        return;
      }
      setState(() {
        latitude = point.latitude;
        longitude = point.longitude;
        location = '';
      });
      return;
    }
    if (mounted && value is String && value != location) {
      setState(() {
        location = value;
        latitude = longitude = null;
      });
    }
  }

  Future<void> _changeTime() async {
    final date = await showDatePicker(
      context: context,
      initialDate: occurred,
      firstDate: DateTime(1900),
      lastDate: DateTime.now(),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(occurred),
    );
    if (time != null && mounted) {
      setState(
        () => occurred = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        ),
      );
    }
  }

  Future<void> _send() async {
    setState(() => sending = true);
    try {
      final incident = await widget.api.createIncident(widget.report.id, {
        'id': id,
        'type': kind.code,
        'description': description.trim(),
        'location': location,
        'occurredAt': occurred.toUtc().toIso8601String(),
        'latitude': latitude,
        'longitude': longitude,
        'photos': photos,
      });
      if (!mounted) return;
      await context.open(
        IncidentReceipt(
          incident: incident,
          api: widget.api,
          report: widget.report,
          submitted: true,
        ),
      );
      if (mounted && ModalRoute.isCurrentOf(context) == true) {
        setState(() => sending = false);
        Navigator.pop(context, true);
      }
    } on LostlyApiException {
      if (mounted) {
        _message(
          'Prijavu nije moguće poslati. Pokušajte ponovo.',
          'Could not send the report. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final report = widget.report;
    final change = context.tr('Promijeni', 'Change');
    Widget heading(String label) => Text(
      label,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: scheme.onSurfaceVariant,
      ),
    );
    Widget changeRow(IconData icon, String label, VoidCallback action) =>
        ListTile(
          leading: Icon(icon, color: scheme.onSurfaceVariant),
          title: Text(label),
          trailing: TextButton(
            onPressed: sending ? null : action,
            child: Text(change),
          ),
        );
    return PopScope(
      canPop: !sending,
      child: Scaffold(
        appBar: AppBar(
          leading: CloseButton(onPressed: sending ? () {} : null),
          title: const LocalizedText(
            'Prijava incidenta',
            'Report an incident',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: scheme.onSurface,
                foregroundColor: scheme.surface,
              ),
              onPressed: sending || picking || description.trim().isEmpty
                  ? null
                  : _send,
              child: sending
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const LocalizedText('Pošalji prijavu', 'Send report'),
            ),
          ),
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          children: [
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                Chip(
                  backgroundColor: incidentTint(context),
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  avatar: Icon(
                    kind.icon,
                    color: incidentInk(context),
                    size: 17,
                  ),
                  label: Text(
                    kind.label(context),
                    style: TextStyle(
                      color: incidentInk(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: sending
                      ? null
                      : () async {
                          final chosen = await _pickKind(context, report);
                          if (mounted && chosen != null) {
                            setState(() => kind = chosen);
                          }
                        },
                  child: Text(
                    change,
                    style: const TextStyle(
                      decoration: TextDecoration.underline,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            incidentCard(
              context,
              Padding(
                padding: const EdgeInsets.all(9),
                child: Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: SizedBox.square(
                        dimension: 44,
                        child: ReportPhoto(
                          url: report.photoUrl,
                          placeholder: const ColoredBox(
                            color: Color(0xFF292C30),
                            child: Icon(
                              Icons.inventory_2_outlined,
                              color: Colors.white70,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: 6,
                            children: [
                              incidentBadge(
                                report.isFound
                                    ? context.tr('PRONAĐENO', 'FOUND')
                                    : context.tr('IZGUBLJENO', 'LOST'),
                                report.isFound
                                    ? LostlyColors.found
                                    : incidentInk(context),
                                report.isFound
                                    ? Colors.white
                                    : incidentTint(context),
                              ),
                              Text(
                                report.code,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          Text(
                            report.title,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            heading(context.tr('Šta se dogodilo?', 'What happened?')),
            const SizedBox(height: 8),
            TextField(
              enabled: !sending,
              minLines: 3,
              maxLines: 5,
              maxLength: 1000,
              onChanged: (value) => setState(() => description = value),
              decoration: InputDecoration(
                hintText: context.tr(
                  'Opišite šta se dogodilo',
                  'Describe what happened',
                ),
                counterText: '',
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: BorderSide(color: scheme.onSurface, width: 2),
                ),
              ),
            ),
            const SizedBox(height: 7),
            Text(
              '${description.characters.length} / 1000',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            Text.rich(
              TextSpan(
                style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 15),
                children: [
                  TextSpan(
                    text: context.tr('Fotografije', 'Photos'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(
                    text: context.tr(
                      ' · dokazi, snimci ekrana',
                      ' · evidence, screenshots',
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final photo in photos)
                  SizedBox.square(
                    dimension: 72,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Image.memory(
                            base64Decode(photo),
                            fit: BoxFit.cover,
                          ),
                        ),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: IconButton.filledTonal(
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            tooltip: context.tr(
                              'Ukloni fotografiju',
                              'Remove photo',
                            ),
                            onPressed: sending
                                ? null
                                : () => setState(() => photos.remove(photo)),
                            icon: const Icon(Icons.close),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (photos.length < 3)
                  SizedBox.square(
                    dimension: 72,
                    child: CustomPaint(
                      foregroundPainter: IncidentDashes(
                        scheme.outline,
                        rounded: true,
                      ),
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          side: BorderSide.none,
                        ),
                        onPressed: sending || picking ? null : _addPhoto,
                        child: Tooltip(
                          message: context.tr('Dodaj fotografiju', 'Add photo'),
                          child: const Icon(Icons.add_a_photo_outlined),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            heading(context.tr('Gdje i kada', 'Where and when')),
            const SizedBox(height: 8),
            incidentCard(
              context,
              Column(
                children: [
                  changeRow(
                    Icons.my_location,
                    location.isNotEmpty
                        ? location
                        : latitude != null && longitude != null
                        ? '${latitude!.toStringAsFixed(4)}, ${longitude!.toStringAsFixed(4)} (GPS)'
                        : context.tr('Dodaj lokaciju', 'Add location'),
                    _changeLocation,
                  ),
                  const Divider(height: 1, indent: 16),
                  changeRow(
                    Icons.schedule,
                    incidentDate(context, occurred, relative: true),
                    _changeTime,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UseGps {
  const _UseGps();
}
