import 'package:flutter/material.dart';

import '../app/messages.dart';

import 'package:mobile_scanner/mobile_scanner.dart';

import '../app/language.dart';
import '../components/community_layout.dart';
import '../components/profile_surface.dart';
import '../models/community.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';

class CommunityJoinScreen extends StatefulWidget {
  const CommunityJoinScreen({super.key, required this.api});

  final LostlyApiService api;

  @override
  State<CommunityJoinScreen> createState() => _CommunityJoinScreenState();
}

class _CommunityJoinScreenState extends State<CommunityJoinScreen> {
  final _code = TextEditingController();
  CommunityInvitePreview? _preview;
  String? _error;
  var _lookingUp = false;
  var _joining = false;
  var _lookupNumber = 0;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _lookup(String value) async {
    final code = _extractInviteCode(value);
    final lookup = ++_lookupNumber;
    if (code == null) {
      setState(() {
        _preview = null;
        _error = null;
        _lookingUp = false;
      });
      return;
    }
    setState(() {
      _lookingUp = true;
      _preview = null;
      _error = null;
    });
    try {
      final preview = await widget.api.previewCommunityInvite(code);
      if (!mounted || lookup != _lookupNumber) return;
      setState(() {
        _preview = preview;
        _lookingUp = false;
      });
    } on LostlyApiException {
      if (!mounted || lookup != _lookupNumber) return;
      setState(() {
        _error = context.tr(
          'Poziv nije pronađen. Provjerite kod ili pokušajte ponovo.',
          'Invitation unavailable. Check the code or try again.',
        );
        _lookingUp = false;
      });
    }
  }

  Future<void> _join() async {
    final invite = _preview?.invite;
    if (invite == null || _joining) return;
    setState(() => _joining = true);
    try {
      final communityId = await widget.api.joinCommunity(
        inviteCode: invite.inviteCode,
      );
      if (mounted) Navigator.pop(context, communityId);
    } on LostlyApiException {
      if (mounted) {
        setState(() {
          _joining = false;
          _error = context.tr(
            'Pridruživanje nije uspjelo. Pokušajte ponovo.',
            'Could not join the community. Try again.',
          );
        });
      }
    }
  }

  Future<void> _scan() async {
    final code = await context.open<String>(const _CommunityQrScanner());
    if (!mounted || code == null) return;
    _code.text = code;
    await _lookup(code);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    appBar: AppBar(
      backgroundColor: context.pageCanvas,
      title: Text(context.tr('Pridruži se zajednici', 'Join a community')),
    ),
    body: SafeArea(
      child: CommunityContent(
        maxWidth: 520,
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
                children: [
                  Text(
                    context.tr('Unesite kod zajednice', 'Enter community code'),
                    style: Theme.of(context).textTheme.displaySmall,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    context.tr(
                      'Unesite kod ili zalijepite pozivni link. Možete i skenirati QR kod.',
                      'Enter a code, paste an invitation link, or scan a QR code.',
                    ),
                    style: TextStyle(color: context.panelMuted),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    controller: _code,
                    enabled: !_joining,
                    textCapitalization: TextCapitalization.characters,
                    autocorrect: false,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 22,
                      letterSpacing: 12,
                      fontWeight: FontWeight.w700,
                    ),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: 'F E R 7 K 3 Q',
                      filled: false,
                      border: InputBorder.none,
                    ),
                    onChanged: _lookup,
                    onSubmitted: _lookup,
                  ),
                  if (_lookingUp)
                    const Padding(
                      padding: EdgeInsets.all(14),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  if (_preview case final preview?)
                    _InvitePreviewCard(preview: preview),
                  if (_preview != null) ...[
                    const SizedBox(height: 12),
                    _InformationHint(
                      icon: Icons.visibility_outlined,
                      text: context.tr(
                        'Članovi vide vaše ime i prijave koje objavite u ovoj zajednici.',
                        'Members can see your name and reports you post in this community.',
                      ),
                    ),
                  ],
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    onPressed: _preview == null || _joining ? null : _join,
                    style: profileButtonStyle(background: LostlyColors.signal),
                    child: _joining
                        ? const SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(context.tr('Pridruži se', 'Join')),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _joining ? null : _scan,
                    icon: const Icon(Icons.qr_code_scanner),
                    label: Text(context.tr('Skeniraj QR kod', 'Scan QR code')),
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

class _InvitePreviewCard extends StatelessWidget {
  const _InvitePreviewCard({required this.preview});

  final CommunityInvitePreview preview;

  @override
  Widget build(BuildContext context) => ProfileSurface(
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              CommunityCategoryIcon(
                category: preview.community.category,
                size: 48,
              ),
              const SizedBox(width: 12),
              const Icon(Icons.check_circle, color: LostlyColors.found),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('Zajednica pronađena', 'Community found'),
                      style: const TextStyle(
                        color: LostlyColors.found,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      preview.community.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    Text(
                      '${preview.community.memberCount} ${context.tr('članova', 'members')}',
                      style: TextStyle(color: context.panelMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, color: context.panelOutline),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                preview.community.isPrivate ? Icons.lock_outline : Icons.public,
                size: 17,
                color: context.panelMuted,
              ),
              const SizedBox(width: 8),
              Text(
                preview.community.isPrivate
                    ? context.tr(
                        'Privatna, pristup kodom bez čekanja',
                        'Private, join directly with the code',
                      )
                    : context.tr('Javna zajednica', 'Public community'),
                style: TextStyle(color: context.panelMuted, fontSize: 12),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

class _InformationHint extends StatelessWidget {
  const _InformationHint({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: context.isDark
          ? Theme.of(context).colorScheme.surfaceContainerHigh
          : const Color(0xFFE2E5E7),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        Icon(icon, size: 18, color: context.panelMuted),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(fontSize: 12, color: context.panelMuted),
          ),
        ),
      ],
    ),
  );
}

class _CommunityQrScanner extends StatefulWidget {
  const _CommunityQrScanner();

  @override
  State<_CommunityQrScanner> createState() => _CommunityQrScannerState();
}

class _CommunityQrScannerState extends State<_CommunityQrScanner> {
  final _scanner = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
  );
  var _handled = false;

  @override
  void dispose() {
    _scanner.dispose();
    super.dispose();
  }

  void _found(BarcodeCapture capture) {
    if (_handled) return;
    for (final barcode in capture.barcodes) {
      final code = _extractInviteCode(barcode.rawValue);
      if (code == null) continue;
      _handled = true;
      Navigator.pop(context, code);
      return;
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(context.tr('Skeniraj QR kod', 'Scan QR code'))),
    body: Stack(
      fit: StackFit.expand,
      children: [
        MobileScanner(
          controller: _scanner,
          onDetect: _found,
          errorBuilder: (context, error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                context.tr(
                  'Kamera nije dostupna. Vratite se i unesite kod ručno.',
                  'Camera unavailable. Go back and enter the code manually.',
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
        Center(
          child: FractionallySizedBox(
            widthFactor: .72,
            heightFactor: .64,
            child: Center(
              child: AspectRatio(
                aspectRatio: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: LostlyColors.signal, width: 4),
                    borderRadius: BorderRadius.circular(24),
                  ),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: 40,
          left: 24,
          right: 24,
          child: Text(
            context.tr(
              'Usmjerite kameru prema pozivnom QR kodu.',
              'Point the camera at the invitation QR code.',
            ),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              shadows: [Shadow(blurRadius: 4, color: Colors.black)],
            ),
          ),
        ),
      ],
    ),
  );
}

String? _extractInviteCode(String? raw) {
  if (raw == null) return null;
  final input = raw.trim();
  final lastPart = Uri.tryParse(input)?.pathSegments.lastOrNull ?? input;
  final code = lastPart.replaceAll(RegExp(r'[^A-Za-z0-9]'), '').toUpperCase();
  return RegExp(r'^[A-Z0-9]{7}$').hasMatch(code) ? code : null;
}
