import 'dart:convert';

import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app/messages.dart';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pdf;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../app/language.dart';
import '../components/report_photo.dart';
import '../models/item_report.dart';
import '../navigation/lostly_navigation.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'admin_report_detail.dart' show showAdminReasonDialog;
import 'incident_screen.dart';

String _code(Map<String, dynamic> incident) =>
    'SIG-${(incident['id'] as String).split('-').last.substring(8).toUpperCase()}';
IncidentKind _kind(Map<String, dynamic> incident) =>
    IncidentKind.values.firstWhere(
      (kind) => kind.code == incident['type'],
      orElse: () => IncidentKind.theft,
    );
String _itemCode(Map<String, dynamic> incident) {
  final id = incident['reportId'] as String?;
  if (id == null) return '';
  return "${incident['reportType'] == 'FOUND' ? 'PRN' : 'IZG'}-${id.substring(id.length - 4).toUpperCase()}";
}

String _status(BuildContext context, Map<String, dynamic> incident) =>
    switch (incident['status']) {
      'OPEN' => context.tr('Primljeno', 'Received'),
      'IN_REVIEW' => context.tr('U pregledu', 'In review'),
      'RESOLVED' || 'CLOSED' => context.tr('Riješeno', 'Resolved'),
      'NEEDS_INFO' => context.tr('Potrebni podaci', 'Information requested'),
      'DISMISSED' || 'REJECTED' => context.tr('Odbijeno', 'Rejected'),
      final String status => status,
      _ => '—',
    };

Widget incidentBadge(String label, Color foreground, Color background) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: foreground,
          fontFamily: 'Barlow Condensed',
          fontWeight: FontWeight.w800,
          letterSpacing: 1,
          fontSize: 13,
        ),
      ),
    );

class IncidentReceipt extends StatelessWidget {
  const IncidentReceipt({
    super.key,
    required this.incident,
    required this.api,
    this.report,
    this.submitted = false,
  });
  final Map<String, dynamic> incident;
  final LostlyApiService api;
  final ItemReport? report;
  final bool submitted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final kind = _kind(incident);
    final code = _code(incident);
    final stamp = incidentDate(
      context,
      DateTime.parse(incident['createdAt'] as String),
      relative: true,
    );
    final isDecided = const {
      'RESOLVED',
      'CLOSED',
      'REJECTED',
      'DISMISSED',
    }.contains(incident['status']);
    final ticketTitle = [
      incident['title'],
      _itemCode(incident),
    ].where((part) => part != '').join(', ');
    return Scaffold(
      appBar: AppBar(title: submitted ? null : Text(code)),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          children: [
            if (submitted) ...[
              Text(
                context.tr('Prijava je poslana', 'Report submitted'),
                style: theme.textTheme.displaySmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                context.tr(
                  'Administrator je pregleda i javlja vam odluku u obavijestima.',
                  'An administrator will review it and notify you of the decision.',
                ),
                style: TextStyle(
                  fontSize: 17,
                  height: 1.4,
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 20),
            ],
            incidentCard(
              context,
              Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        incidentIcon(context, kind.icon, size: 56),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  incidentBadge(
                                    _status(context, incident).toUpperCase(),
                                    scheme.surface,
                                    scheme.onSurface,
                                  ),
                                  Text(
                                    stamp,
                                    style: TextStyle(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Text(
                                kind.label(context),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 17,
                                ),
                              ),
                              Text(
                                ticketTitle,
                                style: TextStyle(
                                  color: scheme.onSurfaceVariant,
                                  fontSize: 15,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Stack(
                    alignment: Alignment.center,
                    clipBehavior: Clip.none,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: CustomPaint(
                          painter: IncidentDashes(scheme.outlineVariant),
                          child: const SizedBox(
                            width: double.infinity,
                            height: 8,
                          ),
                        ),
                      ),
                      for (final left in [true, false])
                        Positioned(
                          left: left ? -8 : null,
                          right: left ? null : -8,
                          child: CircleAvatar(
                            radius: 8,
                            backgroundColor: scheme.surface,
                          ),
                        ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(34, 8, 14, 14),
                    child: Row(
                      children: [
                        Text(
                          code,
                          style: TextStyle(
                            fontFamily: 'Barlow Condensed',
                            fontWeight: FontWeight.w700,
                            color: scheme.onSurfaceVariant,
                            fontSize: 17,
                            letterSpacing: 1,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              radius: 18,
            ),
            const SizedBox(height: 20),
            _Step(0, context.tr('Prijava primljena', 'Report received'), stamp),
            _Step(
              isDecided ? 0 : 1,
              context.tr('Pregled administratora', 'Administrator review'),
              isDecided
                  ? null
                  : incident['status'] == 'IN_REVIEW'
                  ? _status(context, incident)
                  : context.tr('Čeka pregled', 'Awaiting review'),
            ),
            _Step(
              isDecided ? 0 : 2,
              context.tr('Odluka', 'Decision'),
              isDecided ? _status(context, incident) : null,
              last: true,
            ),
            if (incident['status'] == 'NEEDS_INFO' &&
                (incident['infoRequest'] as String?)?.isNotEmpty == true) ...[
              const SizedBox(height: 16),
              incidentNotice(
                context,
                Icons.help_outline,
                '${context.tr('Administrator traži dodatne podatke', 'An administrator needs more information')}: ${incident['infoRequest']}',
                warning: true,
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: () => _reply(context),
                icon: const Icon(Icons.reply_outlined),
                label: const LocalizedText('Odgovori', 'Reply'),
              ),
            ] else if ((incident['infoReply'] as String?)?.isNotEmpty ==
                true) ...[
              const SizedBox(height: 16),
              incidentNotice(
                context,
                Icons.mark_chat_read_outlined,
                '${context.tr('Vaš odgovor', 'Your reply')}: ${incident['infoReply']}',
              ),
            ],
            if (kind == IncidentKind.theft) ...[
              const SizedBox(height: 16),
              incidentNotice(
                context,
                Icons.local_police_outlined,
                context.tr(
                  'Ako ste žrtva krađe, prijavite je i policiji. PDF izvještaj možete priložiti prijavi.',
                  'If you are a victim of theft, report it to the police too. You can attach the PDF to your report.',
                ),
                warning: true,
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ElevatedButton.icon(
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => _IncidentPdf(incident, report),
                  ),
                ),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const LocalizedText(
                  'Preuzmi PDF izvještaj',
                  'Download PDF report',
                ),
              ),
              if (submitted) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => openSafetyReports(context, api),
                  child: const LocalizedText(
                    'Moje sigurnosne prijave',
                    'My safety reports',
                  ),
                ),
                const ReportSuccessHomeAction(),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

extension on IncidentReceipt {
  Future<void> _reply(BuildContext context) async {
    final message = await showAdminReasonDialog(
      context,
      title: context.tr('Odgovor administratoru', 'Reply to administrator'),
      description: incident['infoRequest'] as String?,
      fieldLabel: context.tr('Vaš odgovor', 'Your reply'),
      required: true,
    );
    if (message == null || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final sent = context.tr('Odgovor je poslan.', 'Reply sent.');
    try {
      await api.replyToIncident(incident['id'] as String, message);
      messenger.showSnackBar(SnackBar(content: Text(sent)));
      navigator.pop();
    } on LostlyApiException catch (error) {
      messenger.showSnackBar(SnackBar(content: Text(error.message)));
    }
  }
}

class _Step extends StatelessWidget {
  const _Step(this.state, this.title, this.subtitle, {this.last = false});
  final int state;
  final String title;
  final String? subtitle;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: switch (state) {
                      0 => scheme.onSurface,
                      1 => LostlyColors.signal,
                      _ => null,
                    },
                    border: state == 2
                        ? Border.all(color: scheme.outline, width: 2)
                        : null,
                    boxShadow: state == 1
                        ? [
                            BoxShadow(
                              color: LostlyColors.signal.withValues(alpha: .28),
                              spreadRadius: 4,
                            ),
                          ]
                        : null,
                  ),
                  child: state == 0
                      ? const Icon(
                          Icons.check,
                          color: LostlyColors.signal,
                          size: 16,
                        )
                      : null,
                ),
                if (!last)
                  Expanded(
                    child: ColoredBox(
                      color: state == 0
                          ? scheme.onSurface
                          : scheme.outlineVariant,
                      child: const SizedBox(width: 2),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                      color: state == 2
                          ? scheme.onSurfaceVariant
                          : scheme.onSurface,
                    ),
                  ),
                  if (subtitle != null)
                    Text(
                      subtitle!,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> openSafetyReports(BuildContext context, LostlyApiService api) =>
    Navigator.push<void>(
      context,
      MaterialPageRoute(builder: (_) => _SafetyReports(api)),
    );

Future<void> openIncidentReceipt(
  BuildContext context,
  LostlyApiService api,
  String id,
) async {
  try {
    final incident = await api.getIncident(id);
    if (!context.mounted || ModalRoute.isCurrentOf(context) != true) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => IncidentReceipt(incident: incident, api: api),
      ),
    );
  } on LostlyApiException {
    if (context.mounted) {
      context.showMessage(
        context.tr(
          'Prijavu nije moguće učitati.',
          'Could not load the report.',
        ),
      );
    }
  }
}

class _SafetyReports extends StatefulWidget {
  const _SafetyReports(this.api);
  final LostlyApiService api;
  @override
  State<_SafetyReports> createState() => _SafetyReportsState();
}

String incidentCode(Map<String, dynamic> incident) => _code(incident);
IncidentKind incidentKind(Map<String, dynamic> incident) => _kind(incident);
String incidentItemCode(Map<String, dynamic> incident) => _itemCode(incident);
bool incidentResolved(Map<String, dynamic> incident) => const {
  'RESOLVED',
  'CLOSED',
  'REJECTED',
  'DISMISSED',
}.contains(incident['status']);

String incidentStamp(BuildContext context, Map<String, dynamic> incident) =>
    incidentDate(
      context,
      DateTime.parse(incident['createdAt'] as String),
      relative: true,
    );

Widget incidentStatusBadge(
  BuildContext context,
  Map<String, dynamic> incident,
) => incidentBadge(
  _status(context, incident),
  incidentResolved(incident) ? const Color(0xFF075B43) : LostlyColors.graphite,
  incidentResolved(incident) ? LostlyColors.foundSoft : LostlyColors.signalSoft,
);

Widget incidentTabs(
  BuildContext context,
  bool resolved,
  String active,
  String done,
  ValueChanged<bool> onChanged,
) {
  final scheme = Theme.of(context).colorScheme;
  return Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: scheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        for (final value in [false, true])
          Expanded(
            child: Material(
              color: value == resolved
                  ? scheme.surfaceContainer
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: () => onChanged(value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: 13,
                    horizontal: 4,
                  ),
                  child: Text(
                    value ? done : active,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

Future<void> openIncidentPdf(
  BuildContext context,
  Map<String, dynamic> incident,
) => Navigator.push<void>(
  context,
  MaterialPageRoute(builder: (_) => _IncidentPdf(incident, null)),
);

class _SafetyReportsState extends State<_SafetyReports> {
  late var reports = widget.api.getIncidents();
  bool resolved = false;
  bool opening = false;

  Future<void> _open(String id, {bool pdf = false}) async {
    if (opening) return;
    setState(() => opening = true);
    try {
      if (pdf) {
        final entry = await widget.api.getIncident(id);
        if (mounted) await openIncidentPdf(context, entry);
      } else {
        await openIncidentReceipt(context, widget.api, id);
        if (mounted) {
          setState(() {
            reports = widget.api.getIncidents();
          });
        }
      }
    } on LostlyApiException {
      if (mounted) {
        context.showMessage(
          context.tr(
            'Prijavu nije moguće učitati.',
            'Could not load the report.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const LocalizedText(
        'Moje sigurnosne prijave',
        'My safety reports',
      ),
    ),
    body: FutureBuilder(
      future: reports,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                reports = widget.api.getIncidents();
              }),
              child: const LocalizedText('Pokušaj ponovo', 'Try again'),
            ),
          );
        }
        final entries = snapshot.data;
        if (entries == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final done = entries.where(incidentResolved).length;
        final scheme = Theme.of(context).colorScheme;
        final shown = entries
            .where((entry) => incidentResolved(entry) == resolved)
            .toList();
        return RefreshIndicator(
          onRefresh: () async {
            setState(() {
              reports = widget.api.getIncidents();
            });
            await reports;
          },
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.all(20),
            children: [
              incidentTabs(
                context,
                resolved,
                "${context.tr('Aktivne', 'Active')} ${entries.length - done}",
                "${context.tr('Riješene', 'Resolved')} $done",
                (value) => setState(() => resolved = value),
              ),
              const SizedBox(height: 16),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Center(
                    child: LocalizedText(
                      'Nema sigurnosnih prijava.',
                      'No safety reports yet.',
                    ),
                  ),
                ),
              for (final entry in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: incidentCard(
                    context,
                    Column(
                      children: [
                        ListTile(
                          contentPadding: const EdgeInsets.all(14),
                          leading: incidentIcon(
                            context,
                            incidentKind(entry).icon,
                            size: 56,
                          ),
                          title: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  incidentStatusBadge(context, entry),
                                  Text(
                                    incidentStamp(context, entry),
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodySmall,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 7),
                              Text(
                                incidentKind(entry).label(context),
                                style: const TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                          subtitle: Text(
                            [
                              entry['title'],
                              incidentItemCode(entry),
                            ].where((e) => e != null && e != '').join(', '),
                          ),
                          onTap: opening
                              ? null
                              : () => _open(entry['id'] as String),
                        ),
                        Stack(
                          alignment: Alignment.center,
                          clipBehavior: Clip.none,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                              ),
                              child: CustomPaint(
                                painter: IncidentDashes(scheme.outlineVariant),
                                child: const SizedBox(
                                  width: double.infinity,
                                  height: 8,
                                ),
                              ),
                            ),
                            for (final left in [true, false])
                              Positioned(
                                left: left ? -8 : null,
                                right: left ? null : -8,
                                child: CircleAvatar(
                                  radius: 8,
                                  backgroundColor: Theme.of(context)
                                      .scaffoldBackgroundColor,
                                ),
                              ),
                          ],
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
                          child: Row(
                            children: [
                              const Icon(Icons.receipt_long_outlined),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  incidentCode(entry),
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Barlow Condensed',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 18,
                                    letterSpacing: 1,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: opening
                                    ? null
                                    : () => _open(
                                        entry['id'] as String,
                                        pdf: true,
                                      ),
                                icon: const Icon(Icons.picture_as_pdf_outlined),
                                label: const Text('PDF'),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    ),
    bottomNavigationBar: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: incidentNotice(
          context,
          Icons.lock_outline,
          context.tr(
            'Prijave vidite samo vi i administratori Lostlyja.',
            'Only you and Lostly administrators can see these reports.',
          ),
        ),
      ),
    ),
  );
}

class _IncidentPdf extends StatefulWidget {
  const _IncidentPdf(this.incident, this.report);
  final Map<String, dynamic> incident;
  final ItemReport? report;
  @override
  State<_IncidentPdf> createState() => _IncidentPdfState();
}

class _IncidentPdfState extends State<_IncidentPdf> {
  final generatedAt = DateTime.now();
  bool busy = false;
  Uint8List? webPdf;
  String? pdfLanguage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!kIsWeb) return;
    final language = context.tr('bs', 'en');
    if (language == pdfLanguage) return;
    pdfLanguage = language;
    webPdf = null;
    busy = true;
    _prepareWebPdf(language);
  }

  // Browser share sheets need a recent tap, so prepare the file before sharing.
  Future<void> _prepareWebPdf(String language) async {
    try {
      final bytes = await _pdf();
      if (pdfLanguage == language) webPdf = bytes;
    } catch (_) {
      // Export will retry and present its error if generation fails again.
    } finally {
      if (mounted && pdfLanguage == language) setState(() => busy = false);
    }
  }

  Map<String, dynamic> get incident => widget.incident;
  String get code => _code(incident);
  late final photos = [
    for (final value in (incident['photos'] as List? ?? []).whereType<String>())
      ?_decodePhoto(value),
  ];

  Uint8List? _decodePhoto(String value) {
    try {
      return base64Decode(value);
    } on FormatException {
      return null;
    }
  }

  Future<pdf.ImageProvider?> _evidenceImage(Uint8List bytes) async {
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 320,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final png = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          return png == null ? null : pdf.MemoryImage(png.buffer.asUint8List());
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } catch (_) {
      return null;
    }
  }

  List<(String, String)> _fields(BuildContext context) {
    final coords = (
      incident['latitude'] as num?,
      incident['longitude'] as num?,
    );
    final place = [
      if ((incident['location'] as String?)?.isNotEmpty == true)
        incident['location'],
      if (coords case (final num lat, final num lng))
        '${lat.toStringAsFixed(4)}, ${lng.toStringAsFixed(4)}',
    ];
    return [
      (
        context.tr('Prijavio', 'Reported by'),
        [
          incident['reporter'],
          incident['city'],
        ].whereType<String>().where((part) => part.isNotEmpty).join(', '),
      ),
      (
        context.tr('Predmet', 'Item'),
        [
          incident['title'],
          _itemCode(incident),
          if (incident['category'] case final String category)
            context.categoryLabel(category),
        ].whereType<String>().where((part) => part.isNotEmpty).join(', '),
      ),
      (
        context.tr('Lokacija', 'Location'),
        place.isEmpty ? '—' : place.join('\n'),
      ),
      (
        context.tr('Vrijeme', 'Time'),
        incident['occurredAt'] == null
            ? '—'
            : incidentDate(
                context,
                DateTime.parse(incident['occurredAt'] as String),
              ),
      ),
      (
        context.tr('Opis', 'Description'),
        incident['description'] as String? ?? '—',
      ),
      (context.tr('Status', 'Status'), _status(context, incident)),
    ];
  }

  String _subtitle(BuildContext context) =>
      '${_kind(incident).label(context)}, ${context.tr('generisano', 'generated')} ${incidentDate(context, generatedAt)}';
  String _note(BuildContext context) => context.tr(
    'Dokument je generisan u aplikaciji Lostly i ne zamjenjuje službenu prijavu policiji. Priložite ga pri podnošenju prijave.',
    'This document was generated in Lostly and does not replace an official police report. Attach it when filing a report.',
  );

  Future<Uint8List> _pdf() async {
    final title = context.tr('Izvještaj o incidentu', 'Incident report');
    final fields = _fields(context);
    final subtitle = _subtitle(context);
    final note = _note(context);
    final regular = pdf.Font.ttf(
      await rootBundle.load('assets/fonts/Barlow-Regular.ttf'),
    );
    final bold = pdf.Font.ttf(
      await rootBundle.load('assets/fonts/BarlowCondensed-ExtraBold.ttf'),
    );
    final itemUrl = widget.report?.photoUrl;
    pdf.ImageProvider? itemPhoto;
    if (itemUrl != null) {
      try {
        itemPhoto = itemUrl.startsWith('data:')
            ? pdf.MemoryImage(UriData.parse(itemUrl).contentAsBytes())
            : await networkImage(itemUrl).timeout(const Duration(seconds: 4));
      } on Exception {
        // The listing photo is optional. The uploaded evidence is stored with the incident.
      }
    }
    final evidence = await Future.wait(photos.map(_evidenceImage));
    final doc = pdf.Document(title: title, author: 'Lostly');
    doc.addPage(
      pdf.MultiPage(
        pageFormat: PdfPageFormat.a4,
        theme: pdf.ThemeData.withFont(base: regular, bold: bold),
        build: (_) => [
          pdf.Row(
            mainAxisAlignment: pdf.MainAxisAlignment.spaceBetween,
            children: [
              pdf.Row(
                children: [
                  pdf.Container(
                    width: 18,
                    height: 24,
                    decoration: pdf.BoxDecoration(
                      color: PdfColor.fromInt(0xFFFFC82C),
                      borderRadius: pdf.BorderRadius.circular(4),
                    ),
                    alignment: pdf.Alignment.topCenter,
                    padding: const pdf.EdgeInsets.only(top: 4),
                    child: pdf.Container(
                      width: 5,
                      height: 5,
                      decoration: const pdf.BoxDecoration(
                        color: PdfColors.black,
                        shape: pdf.BoxShape.circle,
                      ),
                    ),
                  ),
                  pdf.SizedBox(width: 8),
                  pdf.Text(
                    'Lostly',
                    style: pdf.TextStyle(font: bold, fontSize: 28),
                  ),
                ],
              ),
              pdf.Text(code, style: pdf.TextStyle(font: bold, fontSize: 22)),
            ],
          ),
          pdf.SizedBox(height: 20),
          pdf.Text(title, style: pdf.TextStyle(font: bold, fontSize: 24)),
          pdf.Text(subtitle),
          pdf.SizedBox(height: 16),
          for (final (label, value) in fields)
            pdf.Padding(
              padding: const pdf.EdgeInsets.only(bottom: 7),
              child: pdf.RichText(
                text: pdf.TextSpan(
                  children: [
                    pdf.TextSpan(
                      text: '$label  ',
                      style: pdf.TextStyle(font: bold),
                    ),
                    pdf.TextSpan(text: value),
                  ],
                ),
              ),
            ),
          pdf.SizedBox(height: 12),
          pdf.Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: pdf.WrapCrossAlignment.center,
            children: [
              for (final photo in evidence.whereType<pdf.ImageProvider>())
                pdf.Image(
                  photo,
                  width: 85,
                  height: 85,
                  fit: pdf.BoxFit.contain,
                ),
              if (itemPhoto != null)
                pdf.Image(
                  itemPhoto,
                  width: 85,
                  height: 85,
                  fit: pdf.BoxFit.contain,
                ),
            ],
          ),
          pdf.SizedBox(height: 16),
          pdf.Text(note, style: const pdf.TextStyle(color: PdfColors.grey700)),
        ],
      ),
    );
    return doc.save();
  }

  Future<void> _export({required bool share}) async {
    final filename = '$code.pdf';
    final bounds = context.findRenderObject() as RenderBox?;
    final origin = bounds == null
        ? null
        : bounds.localToGlobal(Offset.zero) & bounds.size;
    setState(() => busy = true);
    try {
      final bytes = webPdf ?? await _pdf();
      if (!mounted) return;
      if (share) {
        await SharePlus.instance.share(
          ShareParams(
            files: [
              XFile.fromData(
                bytes,
                mimeType: 'application/pdf',
                name: filename,
              ),
            ],
            fileNameOverrides: [filename],
            sharePositionOrigin: origin,
          ),
        );
      } else if (kIsWeb || defaultTargetPlatform == TargetPlatform.iOS) {
        await Printing.sharePdf(
          bytes: bytes,
          filename: filename,
          bounds: origin,
        );
      } else if (defaultTargetPlatform == TargetPlatform.android) {
        await Printing.layoutPdf(onLayout: (_) => bytes, name: filename);
      } else {
        final target = await getSaveLocation(
          suggestedName: filename,
          acceptedTypeGroups: const [
            XTypeGroup(label: 'PDF', extensions: ['pdf']),
          ],
        );
        if (target != null) {
          await XFile.fromData(
            bytes,
            mimeType: 'application/pdf',
            name: filename,
          ).saveTo(target.path);
        }
      }
    } catch (_) {
      if (mounted) {
        context.showMessage(
          context.tr('PDF nije moguće izvesti.', 'Could not export the PDF.'),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = context.tr('Izvještaj o incidentu', 'Incident report');
    const ink = LostlyColors.graphite;
    const muted = Color(0xFF5E6671);
    const heading = TextStyle(
      fontFamily: 'Barlow Condensed',
      fontSize: 23,
      fontWeight: FontWeight.w800,
      color: ink,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(22, 12, 22, 14),
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(6),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22000000),
                  blurRadius: 20,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 20, 18, 44),
              child: DefaultTextStyle(
                style: const TextStyle(
                  fontFamily: 'Barlow',
                  color: ink,
                  fontSize: 15,
                  height: 1.4,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Transform.rotate(
                          angle: -.20,
                          child: Container(
                            width: 22,
                            height: 28,
                            decoration: BoxDecoration(
                              color: LostlyColors.signal,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            alignment: Alignment.topCenter,
                            child: const Padding(
                              padding: EdgeInsets.only(top: 4),
                              child: Icon(Icons.circle, size: 7, color: ink),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(child: Text('Lostly', style: heading)),
                        Flexible(
                          child: Text(
                            code,
                            overflow: TextOverflow.ellipsis,
                            style: heading.copyWith(
                              fontSize: 18,
                              letterSpacing: 1,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Text(title, style: heading),
                    Text(
                      _subtitle(context),
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                    const SizedBox(height: 14),
                    for (final (label, value) in _fields(context))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: '$label  ',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              TextSpan(text: value),
                            ],
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        for (final photo in photos)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: SizedBox.square(
                              dimension: 56,
                              child: Image.memory(
                                photo,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    const Icon(Icons.broken_image_outlined),
                              ),
                            ),
                          ),
                        if (widget.report?.photoUrl case final String url)
                          ClipRRect(
                            borderRadius: BorderRadius.circular(5),
                            child: SizedBox.square(
                              dimension: 56,
                              child: ReportPhoto(
                                url: url,
                                placeholder: const Icon(
                                  Icons.inventory_2_outlined,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      _note(context),
                      style: const TextStyle(color: muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ElevatedButton.icon(
                onPressed: busy ? null : () => _export(share: false),
                icon: busy
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download),
                label: const LocalizedText('Spremi PDF', 'Save PDF'),
              ),
              if (kIsWeb || defaultTargetPlatform != TargetPlatform.linux) ...[
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: ink,
                  ),
                  onPressed: busy ? null : () => _export(share: true),
                  icon: const Icon(Icons.share_outlined),
                  label: const LocalizedText('Podijeli', 'Share'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
