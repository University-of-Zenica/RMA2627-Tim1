import 'package:flutter/material.dart';

import '../app/messages.dart';

import '../app/language.dart';
import '../components/profile_surface.dart';
import '../components/report_photo.dart';
import '../services/lostly_api_service.dart';

Future<void> openAdminReport(
  BuildContext context,
  LostlyApiService api,
  String id,
) => context.open(_AdminReport(api: api, id: id));

class _AdminReport extends StatefulWidget {
  const _AdminReport({required this.api, required this.id});
  final LostlyApiService api;
  final String id;
  @override
  State<_AdminReport> createState() => _AdminReportState();
}

class _AdminReportState extends State<_AdminReport> {
  late Future<Map<String, dynamic>> report = widget.api.adminRequest(
    'GET',
    '/admin/reports/${widget.id}',
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: profileAppBar(context.tr('Objava', 'Post')),
    body: FutureBuilder(
      future: report,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: TextButton(
              onPressed: () => setState(() {
                report = widget.api.adminRequest(
                  'GET',
                  '/admin/reports/${widget.id}',
                );
              }),
              child: const LocalizedText('Pokušaj ponovo', 'Try again'),
            ),
          );
        }
        final data = snapshot.data;
        if (data == null) {
          return const Center(child: CircularProgressIndicator());
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              data['title'] as String,
              style: Theme.of(context).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            Text(
              [
                data['author'],
                data['location'],
              ].whereType<String>().join(' · '),
            ),
            if (data['description'] != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Text(data['description'] as String),
              ),
            for (final photo in (data['photos'] as List).whereType<String>())
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: ReportPhoto(
                      url: photo,
                      placeholder: const Icon(
                        Icons.image_not_supported_outlined,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

/// Asks the administrator to confirm an action, optionally with a message.
///
/// Returns null when cancelled, otherwise the trimmed message ('' when the
/// dialog has no text field). The dialog owns its text controller, so the
/// field stays valid while the dialog animates closed.
Future<String?> showAdminReasonDialog(
  BuildContext context, {
  required String title,
  String? fieldLabel,
  String? description,
  bool required = false,
}) => showDialog<String>(
  context: context,
  builder: (_) => _AdminReasonDialog(
    title: title,
    fieldLabel: fieldLabel,
    description: description,
    required: required,
  ),
);

class _AdminReasonDialog extends StatefulWidget {
  const _AdminReasonDialog({
    required this.title,
    required this.fieldLabel,
    required this.description,
    required this.required,
  });
  final String title;
  final String? fieldLabel;
  final String? description;
  final bool required;

  @override
  State<_AdminReasonDialog> createState() => _AdminReasonDialogState();
}

class _AdminReasonDialogState extends State<_AdminReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _canSubmit => !widget.required || _controller.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: Text(widget.title),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.description != null) Text(widget.description!),
        if (widget.description != null && widget.fieldLabel != null)
          const SizedBox(height: 12),
        if (widget.fieldLabel != null)
          TextField(
            controller: _controller,
            autofocus: true,
            maxLines: 3,
            maxLength: 2000,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(labelText: widget.fieldLabel),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const LocalizedText('Odustani', 'Cancel'),
      ),
      FilledButton(
        onPressed: _canSubmit
            ? () => Navigator.pop(context, _controller.text.trim())
            : null,
        child: const LocalizedText('Potvrdi', 'Confirm'),
      ),
    ],
  );
}

/// The server's message for an admin action, or a generic fallback.
String adminErrorMessage(BuildContext context, Object error) =>
    error is LostlyApiException && error.message.trim().isNotEmpty
    ? error.message
    : context.tr('Radnja nije uspjela.', 'The action failed.');
