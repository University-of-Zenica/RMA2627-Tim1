import '../app/language.dart';

import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../components/profile_surface.dart';
import '../models/lostly_user.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import 'change_password_screen.dart';
import '../app/messages.dart';

class EditProfileScreen extends StatefulWidget {
  const EditProfileScreen({
    super.key,
    required this.user,
    required this.apiService,
  });

  final LostlyUser user;
  final LostlyApiService apiService;

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _nameController = TextEditingController(text: widget.user.name);
  late final _phoneController = TextEditingController(
    text: widget.user.phone ?? '',
  );
  late String? _city = widget.user.city;
  String? _avatar;
  bool _picking = false;
  bool _saving = false;

  static const _cities = [
    'Sarajevo',
    'Banja Luka',
    'Bihać',
    'Mostar',
    'Tuzla',
    'Zenica',
    'Travnik',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameController.text.trim();
    if (name.length < 2 || name.length > 100) {
      context.showMessage('Ime mora imati 2 do 100 znakova.');
      return;
    }

    setState(() => _saving = true);
    try {
      final user = await widget.apiService.updateProfile(
        name: name,
        phone: _phoneController.text.trim().isEmpty
            ? null
            : _phoneController.text.trim(),
        city: _city,
        avatar: _avatar,
      );
      if (mounted) Navigator.of(context).pop(user);
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickAvatar() async {
    setState(() => _picking = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 512,
        maxHeight: 512,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      if (await file.length() > 10 * 1024 * 1024) {
        if (mounted) context.showMessage('Odaberite manju fotografiju.');
        return;
      }
      final codec = await ui.instantiateImageCodec(
        await file.readAsBytes(),
        targetWidth: 192,
        targetHeight: 192,
        allowUpscaling: false,
      );
      try {
        final frame = await codec.getNextFrame();
        try {
          final bytes = await frame.image.toByteData(
            format: ui.ImageByteFormat.png,
          );
          if (bytes != null && mounted) {
            setState(() => _avatar = base64Encode(bytes.buffer.asUint8List()));
          }
        } finally {
          frame.image.dispose();
        }
      } finally {
        codec.dispose();
      }
    } on Exception {
      if (mounted) context.showMessage('Fotografija se ne može otvoriti.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.pageCanvas,
    appBar: profileAppBar(context.tr('Uredi profil', 'Edit profile')),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        children: [
          Align(
            alignment: Alignment.centerLeft,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                ProfileAvatar(
                  name: widget.user.name,
                  image: profileAvatarImage(_avatar ?? widget.user.avatar),
                ),
                Positioned(
                  right: -8,
                  bottom: -4,
                  child: CircleAvatar(
                    radius: 23,
                    backgroundColor: context.pageCanvas,
                    child: CircleAvatar(
                      radius: 20,
                      backgroundColor: LostlyColors.graphite,
                      child: IconButton(
                        tooltip: 'Promijeni fotografiju',
                        onPressed: _saving || _picking ? null : _pickAvatar,
                        icon: const Icon(
                          Icons.camera_alt_outlined,
                          color: Colors.white,
                          size: 22,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          _FieldLabel(context.tr('Ime i prezime', 'Full name')),
          TextField(
            controller: _nameController,
            style: const TextStyle(fontSize: 16),
            maxLength: 100,
            decoration: _field(context, counterText: ''),
          ),
          const SizedBox(height: 8),
          const LocalizedText(
            'Drugi vide samo vaše ime.',
            'Other people only see your first name.',
            style: TextStyle(color: LostlyColors.mutedText, fontSize: 14),
          ),
          const SizedBox(height: 20),
          const _FieldLabel('Email'),
          InputDecorator(
            decoration: _field(
              context,
              fillColor: context.isDark ? null : const Color(0xFFF2F3F4),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.user.email,
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                if (widget.user.emailVerified)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: profileMint,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_outlined,
                          size: 15,
                          color: profileMuted,
                        ),
                        SizedBox(width: 4),
                        LocalizedText(
                          'Potvrđen',
                          'Verified',
                          style: TextStyle(
                            color: Color(0xFF085B47),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          _FieldLabel(context.tr('Telefon (opcionalno)', 'Phone (optional)')),
          TextField(
            controller: _phoneController,
            style: const TextStyle(fontSize: 16),
            keyboardType: TextInputType.phone,
            maxLength: 30,
            decoration: _field(
              context,
              hintText: '+387 61 234 567',
              counterText: '',
            ),
          ),
          const SizedBox(height: 4),
          const LocalizedText(
            'Prikazuje se samo osobi čiji zahtjev prihvatite.',
            'Only the person whose request you accept can see it.',
            style: TextStyle(color: LostlyColors.mutedText, fontSize: 14),
          ),
          const SizedBox(height: 20),
          _FieldLabel(context.tr('Grad', 'City')),
          DropdownButtonFormField<String>(
            initialValue: _city,
            isExpanded: true,
            style: TextStyle(
              fontSize: 16,
              color: context.panelText,
              fontFamily: 'Barlow',
            ),
            decoration: _field(
              context,
              hintText: context.tr('Odaberite grad', 'Select a city'),
            ),
            items: [
              for (final city in _cities)
                DropdownMenuItem(value: city, child: Text(city)),
              if (_city != null && !_cities.contains(_city))
                DropdownMenuItem(value: _city, child: Text(_city!)),
            ],
            onChanged: (city) => setState(() => _city = city),
          ),
          const SizedBox(height: 32),
          _ProfileAction(
            icon: Icons.key_outlined,
            label: context.tr('Promijeni lozinku', 'Change password'),
            onTap: () async {
              final changed = await context.open<bool>(
                ChangePasswordScreen(apiService: widget.apiService),
              );
              if (changed == true && context.mounted) {
                context.showMessage('Lozinka je promijenjena.');
              }
            },
          ),
          const SizedBox(height: 18),
          SizedBox(
            height: 58,
            child: FilledButton(
              onPressed: _saving || _picking ? null : _save,
              style: profileButtonStyle(background: LostlyColors.signal),
              child: _saving
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const LocalizedText(
                      'Sačuvaj promjene',
                      'Save changes',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
            ),
          ),
        ],
      ),
    ),
  );
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      label,
      style: const TextStyle(
        color: Color(0xFF555B61),
        fontSize: 16,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class _ProfileAction extends StatelessWidget {
  const _ProfileAction({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ProfileSurface(
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF555B61)),
            const SizedBox(width: 18),
            Expanded(child: Text(label, style: const TextStyle(fontSize: 17))),
            const Icon(Icons.chevron_right, color: Color(0xFF555B61)),
          ],
        ),
      ),
    ),
  );
}

InputDecoration _field(
  BuildContext context, {
  Color? fillColor,
  String? hintText,
  String? counterText,
}) => InputDecoration(
  filled: true,
  fillColor: fillColor ?? context.panelColor,
  hintText: hintText,
  counterText: counterText,
  contentPadding: const EdgeInsets.symmetric(horizontal: 17, vertical: 16),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: const BorderSide(color: Color(0xFFCDD2D6)),
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: context.panelText, width: 2),
  ),
);
