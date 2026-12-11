import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/act.dart';

/// Lets the user choose a JPEG or PNG and uploads it to the given endpoint. Returns true if saved.
Future<bool> pickAndUploadPhoto(BuildContext context, WidgetRef ref, String path) async {
  final picked = await FilePicker.platform.pickFiles(type: FileType.image, withData: true);
  final file = picked?.files.single;
  if (file == null || file.bytes == null) return false;
  if (!context.mounted) return false;
  final form = FormData.fromMap({'photo': MultipartFile.fromBytes(file.bytes!, filename: file.name)});
  final reply = await act(context, ref, (d) => d.post(path, data: form), done: 'Photo saved.');
  return reply != null;
}
