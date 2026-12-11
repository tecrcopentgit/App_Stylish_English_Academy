import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../widgets/kit.dart';
import 'api_client.dart';

/// Runs one API call, shows the server's message and tells the caller whether it worked.
Future<Response<dynamic>?> act(BuildContext context, WidgetRef ref, Future<Response<dynamic>> Function(Dio dio) run, {String? done}) async {
  try {
    final reply = await run(ref.read(apiProvider).dio);
    final data = reply.data;
    final message = done ?? (data is Map && data['detail'] != null ? '${data['detail']}' : null);
    if (context.mounted && message != null) toast(context, message);
    return reply;
  } catch (e) {
    if (context.mounted) toast(context, errorMessage(e));
    return null;
  }
}

/// Small dialog that asks for one line of text. Returns null if cancelled.
Future<String?> askText(BuildContext context, String title, {String? hint, String initial = '', TextInputType? type, bool obscure = false}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (_) => AlertDialog(
      title: Text(title),
      content: TextField(controller: c, autofocus: true, keyboardType: type, obscureText: obscure, decoration: InputDecoration(hintText: hint)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(90, 44)), onPressed: () => Navigator.pop(context, c.text.trim()), child: const Text('OK')),
      ],
    ),
  );
}

Future<bool> confirm(BuildContext context, String title, String body) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(title: Text(title), content: Text(body), actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
        FilledButton(style: FilledButton.styleFrom(minimumSize: const Size(90, 44)), onPressed: () => Navigator.pop(context, true), child: const Text('Yes')),
      ]),
    ) ??
    false;
