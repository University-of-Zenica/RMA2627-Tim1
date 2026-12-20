import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../components/profile_surface.dart';

import 'package:image_picker/image_picker.dart';

import '../components/lostly_avatar.dart';
import '../components/lostly_message_bubble.dart';
import '../models/chat_message.dart';
import '../models/chat_preview.dart';
import '../services/lostly_api_service.dart';
import '../theme/colors.dart';
import '../app/messages.dart';

class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.chat, required this.apiService});

  final ChatPreview chat;
  final LostlyApiService apiService;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _controller = TextEditingController();
  var _messages = <ChatMessage>[];
  var _isSending = false;
  late final Timer _timer;

  // Nove poruke se provjeravaju svake 3 sekunde.
  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _load());
  }

  @override
  void dispose() {
    _timer.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final messages = await widget.apiService.getMessages(widget.chat.id);
      if (mounted) setState(() => _messages = messages);
    } on LostlyApiException {
      // Sljedeća provjera pokušava ponovo.
    }
  }

  Future<void> _sendImage() async {
    // Slika se smanji prije slanja.
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1280,
      imageQuality: 70,
    );
    if (file != null) await _send(image: await file.readAsBytes());
  }

  Future<void> _send({Uint8List? image}) async {
    final text = image == null ? _controller.text.trim() : '';
    if ((text.isEmpty && image == null) || _isSending) return;
    setState(() => _isSending = true);
    try {
      await widget.apiService.sendMessage(widget.chat.id, text, image: image);
      if (image == null) _controller.clear();
      await _load();
    } on LostlyApiException catch (error) {
      if (mounted) context.showMessage(error.message);
    } finally {
      if (mounted) setState(() => _isSending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      titleSpacing: 0,
      title: Row(
        children: [
          LostlyAvatar(name: widget.chat.name),
          const SizedBox(width: 12),
          Text(widget.chat.name, style: const TextStyle(fontSize: 18)),
        ],
      ),
    ),
    body: SafeArea(
      child: Column(
        children: [
          ListTile(
            tileColor: context.panelColor,
            leading: Icon(
              Icons.circle,
              size: 12,
              color: widget.chat.isFound
                  ? LostlyColors.found
                  : LostlyColors.lost,
            ),
            title: Text(widget.chat.itemTitle),
            subtitle: Text(widget.chat.isFound ? 'PRONAĐENO' : 'IZGUBLJENO'),
          ),
          Expanded(
            child: ListView(
              reverse: true,
              padding: const EdgeInsets.all(16),
              children: [
                for (final message in _messages.reversed)
                  LostlyMessageBubble(
                    message: message,
                    image: message.hasImage
                        ? NetworkImage(
                            widget.apiService.messageImageUrl(message.id),
                            headers: widget.apiService.authHeaders,
                          )
                        : null,
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Pošalji sliku',
                  onPressed: _sendImage,
                  icon: const Icon(Icons.add_photo_alternate_outlined),
                ),
                Expanded(
                  child: TextField(
                    controller: _controller,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      hintText: 'Napišite poruku',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  tooltip: 'Pošalji',
                  onPressed: _send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
