import 'package:flutter/material.dart';

import '../app/messages.dart';

import '../app/language.dart';
import '../components/report_photo.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'incident_receipt.dart';
import 'incident_screen.dart';
import 'admin_report_detail.dart';

class AdminSecurityScreen extends StatefulWidget {
  const AdminSecurityScreen({super.key, required this.api, this.onChanged});
  final LostlyApiService api;
  final VoidCallback? onChanged;

  @override
  State<AdminSecurityScreen> createState() => _AdminSecurityScreenState();
}

class _AdminSecurityScreenState extends State<AdminSecurityScreen> {
  late Future<List<Map<String, dynamic>>> incidents = load();
  bool resolved = false;
  IncidentKind? filter;

  Future<List<Map<String, dynamic>>> load() async {
    final data = await widget.api.adminRequest('GET', '/admin/incidents');
    return (data['incidents'] as List).cast<Map<String, dynamic>>();
  }

  Future<void> refresh() async {
    setState(() {
      incidents = load();
    });
    await incidents;
    if (mounted) widget.onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder(
      future: incidents,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: refresh,
              child: const LocalizedText('Pokušaj ponovo', 'Try again'),
            ),
          );
        }
        final entries = snapshot.data;
        if (entries == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final pending = entries.where((e) => !incidentResolved(e)).length;
        final shown = entries
            .where(
              (e) =>
                  incidentResolved(e) == resolved &&
                  (filter == null || e['type'] == filter!.code),
            )
            .toList();
        return RefreshIndicator(
          onRefresh: refresh,
          child: ListView(
            padding: const EdgeInsets.all(20),
            physics: const AlwaysScrollableScrollPhysics(),
            children: [
              incidentTabs(
                context,
                resolved,
                '${context.tr('Za obradu', 'Pending')} $pending',
                context.tr('Riješeno', 'Resolved'),
                (value) => setState(() => resolved = value),
              ),
              const SizedBox(height: 14),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final kind in <IncidentKind?>[
                      null,
                      ...IncidentKind.values,
                    ])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(
                            kind?.label(context) ?? context.tr('Sve', 'All'),
                          ),
                          selected: filter == kind,
                          onSelected: (_) => setState(() => filter = kind),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(
                    child: LocalizedText('Nema prijava.', 'No reports.'),
                  ),
                ),
              for (final entry in shown)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: incidentCard(
                    context,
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
                              securityBadge(context, entry),
                              Text(
                                incidentStamp(context, entry),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          const SizedBox(height: 5),
                          Text(
                            entry['title'] as String? ??
                                incidentKind(entry).label(context),
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                      subtitle: Text(
                        [
                          incidentCode(entry),
                          if (entry['photoCount'] != null)
                            "${entry['photoCount']} ${context.tr('fotografija', 'photos')}",
                          if ((entry['location'] as String?)?.isNotEmpty ==
                              true)
                            entry['location'],
                        ].join(' · '),
                      ),
                      onTap: () async {
                        await context.open(
                          _AdminIncident(
                            api: widget.api,
                            id: entry['id'] as String,
                          ),
                        );
                        if (!mounted) return;
                        await refresh();
                      },
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

Widget securityBadge(BuildContext context, Map<String, dynamic> entry) {
  final kind = incidentKind(entry);
  final scheme = Theme.of(context).colorScheme;
  if (incidentResolved(entry) || entry['status'] == 'NEEDS_INFO') {
    return incidentStatusBadge(context, entry);
  }
  final high = kind == IncidentKind.theft;
  final dispute = kind == IncidentKind.ownership;
  return incidentBadge(
    high ? context.tr('Visok prioritet', 'High priority') : kind.label(context),
    high
        ? incidentInk(context)
        : dispute
        ? LostlyColors.graphite
        : scheme.onSurfaceVariant,
    high
        ? incidentTint(context)
        : dispute
        ? LostlyColors.signalSoft
        : scheme.surfaceContainerHighest,
  );
}

class _AdminIncident extends StatefulWidget {
  const _AdminIncident({required this.api, required this.id});
  final LostlyApiService api;
  final String id;
  @override
  State<_AdminIncident> createState() => _AdminIncidentState();
}

class _AdminIncidentState extends State<_AdminIncident> {
  late Future<Map<String, dynamic>> incident = load();
  bool busy = false;

  Future<Map<String, dynamic>> load() async {
    final data = await widget.api.adminRequest(
      'GET',
      '/admin/incidents/${widget.id}',
    );
    return Map<String, dynamic>.from(data['incident'] as Map);
  }

  Future<void> act(String action, String label) async {
    final requestInfo = action == 'request_info';
    final reason = await showAdminReasonDialog(
      context,
      title: label,
      required: requestInfo,
      description: requestInfo
          ? context.tr(
              'Korisnik će dobiti obavijest i moći će odgovoriti na poruku.',
              'The user is notified and can reply to your message.',
            )
          : null,
      fieldLabel: requestInfo
          ? context.tr('Poruka korisniku', 'Message to the user')
          : context.tr('Razlog (neobavezno)', 'Reason (optional)'),
    );
    if (reason == null || !mounted) return;
    setState(() => busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api.adminRequest(
        'POST',
        '/admin/incidents/${widget.id}',
        body: {'action': action, if (reason.isNotEmpty) 'reason': reason},
      );
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            requestInfo
                ? context.tr(
                    'Zahtjev za podacima je poslan.',
                    'Information request sent.',
                  )
                : context.tr('Prijava je obrađena.', 'Report processed.'),
          ),
        ),
      );
      Navigator.pop(context);
    } catch (error) {
      if (!mounted) return;
      messenger.showSnackBar(
        SnackBar(content: Text(adminErrorMessage(context, error))),
      );
      setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: incident,
    builder: (context, snapshot) {
      final entry = snapshot.data;
      final scheme = Theme.of(context).colorScheme;
      if (entry == null) {
        return Scaffold(
          appBar: AppBar(),
          body: Center(
            child: snapshot.hasError
                ? TextButton(
                    onPressed: () => setState(() {
                      incident = load();
                    }),
                    child: const LocalizedText('Pokušaj ponovo', 'Try again'),
                  )
                : const CircularProgressIndicator(),
          ),
        );
      }
      final kind = incidentKind(entry);
      final photos = (entry['photos'] as List? ?? [])
          .whereType<String>()
          .toList();
      final prior = entry['priorCount'] as int? ?? 0;
      final author = entry['author'] as String? ?? '';
      final reporter = entry['reporter'] as String? ?? '';
      return Scaffold(
        appBar: AppBar(title: Text(incidentCode(entry))),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                securityBadge(context, entry),
                incidentBadge(
                  kind.label(context),
                  incidentInk(context),
                  incidentTint(context),
                ),
                Text(incidentStamp(context, entry)),
              ],
            ),
            const SizedBox(height: 14),
            if (entry['reportId'] != null) ...[
              incidentCard(
                context,
                ListTile(
                  leading: incidentIcon(context, Icons.inventory_2_outlined),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openAdminReport(
                    context,
                    widget.api,
                    entry['reportId'] as String,
                  ),
                  title: Text(
                    entry['title'] as String? ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    [
                      incidentItemCode(entry),
                      author,
                    ].where((e) => e.isNotEmpty).join(' · '),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            incidentCard(
              context,
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          child: Text(
                            reporter.isEmpty ? '?' : reporter[0].toUpperCase(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            [
                              reporter,
                              context.tr('prijavljuje', 'reports'),
                            ].join(' '),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Text(
                      entry['description'] as String? ?? '—',
                      style: TextStyle(
                        color: scheme.onSurfaceVariant,
                        fontSize: 15,
                        height: 1.5,
                      ),
                    ),
                    if (photos.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final photo in photos)
                            GestureDetector(
                              onTap: () => showDialog<void>(
                                context: context,
                                builder: (_) => Dialog(
                                  child: InteractiveViewer(
                                    child: ReportPhoto(
                                      url: photo,
                                      placeholder: const Icon(
                                        Icons.broken_image,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(12),
                                child: SizedBox.square(
                                  dimension: 70,
                                  child: ReportPhoto(
                                    url: photo,
                                    placeholder: incidentIcon(
                                      context,
                                      Icons.image_outlined,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                    if ((entry['location'] as String?)?.isNotEmpty == true) ...[
                      const SizedBox(height: 12),
                      Text(
                        entry['location'] as String,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if ((entry['infoRequest'] as String?)?.isNotEmpty == true) ...[
              const SizedBox(height: 12),
              incidentNotice(
                context,
                Icons.help_outline,
                '${context.tr('Traženi podaci', 'Information requested')}: ${entry['infoRequest']}',
                warning: entry['status'] == 'NEEDS_INFO',
              ),
            ],
            if ((entry['infoReply'] as String?)?.isNotEmpty == true) ...[
              const SizedBox(height: 12),
              incidentNotice(
                context,
                Icons.reply_outlined,
                '${context.tr('Odgovor korisnika', 'User reply')}: ${entry['infoReply']}',
              ),
            ] else if (entry['status'] == 'NEEDS_INFO') ...[
              const SizedBox(height: 8),
              Text(
                context.tr(
                  'Čeka se odgovor korisnika.',
                  'Waiting for the user to reply.',
                ),
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
            ],
            if (prior > 0) ...[
              const SizedBox(height: 12),
              incidentNotice(
                context,
                Icons.history,
                context.tr(
                  'Korisnik $author ima $prior ranijih prijava, ${entry['priorRejected'] ?? 0} neosnovanih.',
                  'User $author has $prior previous reports, ${entry['priorRejected'] ?? 0} dismissed.',
                ),
              ),
            ],
          ],
        ),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!incidentResolved(entry) && entry['reportId'] != null)
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: LostlyColors.signal,
                      foregroundColor: LostlyColors.graphite,
                    ),
                    onPressed: busy
                        ? null
                        : () => act(
                            'stolen',
                            context.tr(
                              'Označi predmet kao ukraden',
                              'Mark item as stolen',
                            ),
                          ),
                    icon: const Icon(Icons.gpp_maybe_outlined),
                    label: const LocalizedText(
                      'Označi predmet kao ukraden',
                      'Mark item as stolen',
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => openIncidentPdf(context, entry),
                      icon: const Icon(Icons.picture_as_pdf_outlined),
                      label: const Text('PDF'),
                    ),
                    if (!incidentResolved(entry)) ...[
                      OutlinedButton(
                        onPressed: busy
                            ? null
                            : () => act(
                                'request_info',
                                context.tr(
                                  'Traži podatke',
                                  'Request information',
                                ),
                              ),
                        child: const LocalizedText(
                          'Traži podatke',
                          'Request information',
                        ),
                      ),
                      if (entry['reportId'] != null)
                        OutlinedButton(
                          onPressed: busy
                              ? null
                              : () => act(
                                  'remove',
                                  context.tr('Ukloni objavu', 'Remove listing'),
                                ),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: incidentInk(context),
                          ),
                          child: const LocalizedText(
                            'Ukloni objavu',
                            'Remove listing',
                          ),
                        ),
                    ],
                  ],
                ),
                if (!incidentResolved(entry))
                  TextButton(
                    onPressed: busy
                        ? null
                        : () => act(
                            'dismiss',
                            context.tr(
                              'Zatvori kao neosnovano',
                              'Dismiss as unfounded',
                            ),
                          ),
                    child: const LocalizedText(
                      'Zatvori kao neosnovano',
                      'Dismiss as unfounded',
                    ),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}
