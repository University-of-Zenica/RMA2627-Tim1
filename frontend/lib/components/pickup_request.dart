import 'package:flutter/material.dart';

import '../app/language.dart';
import '../app/messages.dart';
import '../services/lostly_api_service.dart';

/// Equal-width actions that stack on very narrow screens or large text.
class PickupAnswerButtons extends StatelessWidget {
  const PickupAnswerButtons({super.key, required this.onAnswer});

  final ValueChanged<bool>? onAnswer;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    const size = Size(0, 52);
    const padding = EdgeInsets.symmetric(horizontal: 12, vertical: 12);
    const textStyle = TextStyle(fontSize: 16, fontWeight: FontWeight.w700);
    final decline = OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: size,
        padding: padding,
        shape: shape,
        textStyle: textStyle,
      ),
      onPressed: onAnswer == null ? null : () => onAnswer!(false),
      child: const LocalizedText(
        'Odbij',
        'Decline',
        textAlign: TextAlign.center,
      ),
    );
    final accept = FilledButton(
      style: FilledButton.styleFrom(
        minimumSize: size,
        padding: padding,
        shape: shape,
        textStyle: textStyle,
      ),
      onPressed: onAnswer == null ? null : () => onAnswer!(true),
      child: const LocalizedText(
        'Prihvati',
        'Accept',
        textAlign: TextAlign.center,
      ),
    );
    return ResponsiveActionPair(primary: accept, secondary: decline);
  }
}

/// Keeps paired actions separated, equally sized and readable at narrow widths.
class ResponsiveActionPair extends StatelessWidget {
  const ResponsiveActionPair({
    super.key,
    required this.primary,
    required this.secondary,
    this.minRowWidth = 220,
  });

  final Widget primary;
  final Widget secondary;
  final double minRowWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) =>
        constraints.maxWidth <
            MediaQuery.textScalerOf(context).scale(minRowWidth)
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [primary, secondary],
          )
        : IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Expanded(child: secondary),
                Expanded(child: primary),
              ],
            ),
          ),
  );
}

Future<bool> answerPickupRequest(
  BuildContext context,
  LostlyApiService api, {
  required String reportId,
  required String matchId,
  required bool accept,
}) async {
  try {
    await api.answerPickup(reportId, matchId, accept: accept);
    if (context.mounted) {
      context.showMessage(
        accept
            ? context.tr(
                'Zahtjev prihvaćen. Dogovorite preuzimanje.',
                'Request accepted. Arrange the pickup.',
              )
            : context.tr('Zahtjev odbijen.', 'Request declined.'),
      );
    }
    return true;
  } on LostlyApiException catch (error) {
    if (context.mounted) context.showMessage(error.message);
    return false;
  }
}

/// The owner asks the finder for their item, describing a detail only the
/// owner would know. Returns whether the request was sent.
Future<bool> sendPickupRequest(
  BuildContext context,
  LostlyApiService api, {
  required String foundReportId,
  required String matchId,
}) async {
  var draft = '';
  final message = await showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, update) => AlertDialog(
        title: const LocalizedText('Ovo je moje', 'This is mine'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const LocalizedText(
                'Opišite nešto što samo vlasnik zna: sadržaj, oznake ili oštećenja. Pronalazač to provjerava prije nego prihvati zahtjev.',
                'Describe something only the owner would know: contents, marks or damage. The finder checks it before accepting.',
              ),
              const SizedBox(height: 12),
              TextField(
                autofocus: true,
                maxLength: 500,
                minLines: 2,
                maxLines: 4,
                decoration: InputDecoration(
                  labelText: context.tr(
                    'Dokaz vlasništva',
                    'Proof of ownership',
                  ),
                ),
                onChanged: (value) => update(() => draft = value.trim()),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const LocalizedText('Odustani', 'Cancel'),
          ),
          FilledButton(
            onPressed: draft.isEmpty
                ? null
                : () => Navigator.pop(context, draft),
            child: const LocalizedText('Pošalji zahtjev', 'Send request'),
          ),
        ],
      ),
    ),
  );
  if (message == null || !context.mounted) return false;
  try {
    await api.requestPickup(foundReportId, matchId, message);
    if (context.mounted) {
      context.showMessage(
        context.tr(
          'Zahtjev poslan. Obavijestit ćemo vas kada pronalazač odgovori.',
          'Request sent. We will notify you when the finder answers.',
        ),
      );
    }
    return true;
  } on LostlyApiException catch (error) {
    if (context.mounted) context.showMessage(error.message);
    return false;
  }
}

/// The label of the owner's main action for a found item, by the state of
/// their pickup request.
String pickupActionLabel(BuildContext context, String? requestStatus) =>
    switch (requestStatus) {
      'PENDING' => context.tr('Zahtjev poslan', 'Request sent'),
      'ACCEPTED' => context.tr('Dogovori preuzimanje', 'Arrange pickup'),
      'REJECTED' => context.tr('Zahtjev odbijen', 'Request declined'),
      _ => context.tr('Ovo je moje', 'This is mine'),
    };
