import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/app_theme.dart';
import '../../widgets/page_header.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, this.hint = 'Ask about your studies'});

  final String hint;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  final List<(bool, String)> _messages = [];
  String? _conversation;
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final message = _text.text.trim();
    if (message.isEmpty || _busy) return;
    setState(() {
      _messages.add((true, message));
      _busy = true;
      _text.clear();
    });
    try {
      final r = await ref.read(apiProvider).dio.post('/ai/chat/', data: {'message': message, if (_conversation != null) 'conversation': _conversation});
      _conversation = '${r.data['conversation']}';
      setState(() => _messages.add((false, '${r.data['answer']}')));
    } catch (e) {
      setState(() => _messages.add((false, errorMessage(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      if (_scroll.hasClients) _scroll.animateTo(_scroll.position.maxScrollExtent, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        const PageHeader('AI Tutor', subtitle: 'Answers use only what you are allowed to see'),
        Expanded(
          child: _messages.isEmpty
              ? Center(child: Padding(padding: const EdgeInsets.all(32), child: Text(widget.hint, textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleMedium)))
              : ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  itemCount: _messages.length,
                  itemBuilder: (context, i) {
                    final (mine, text) = _messages[i];
                    return Align(
                      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
                      child: Container(
                        margin: const EdgeInsets.symmetric(vertical: 5),
                        padding: const EdgeInsets.all(14),
                        constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.8),
                        decoration: BoxDecoration(
                          color: mine ? Brand.navy : Brand.sun.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(22),
                        ),
                        child: SelectableText(text, style: TextStyle(color: mine ? Colors.white : null)),
                      ),
                    );
                  },
                ),
        ),
        if (_messages.isNotEmpty) const Padding(padding: EdgeInsets.only(bottom: 4), child: Text('AI-generated. Check important facts.', style: TextStyle(fontSize: 11))),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(children: [
            Expanded(child: TextField(controller: _text, onSubmitted: (_) => _send(), textInputAction: TextInputAction.send, decoration: const InputDecoration(hintText: 'Type your question'))),
            const SizedBox(width: 8),
            IconButton.filled(onPressed: _busy ? null : _send, icon: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_rounded)),
          ]),
        ),
      ]);
}
