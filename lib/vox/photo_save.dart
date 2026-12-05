// MeshCore Open TAK - saving a photo message (VI1) from the chat.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../helpers/snack_bar_builder.dart';
import '../l10n/l10n.dart';
import '../utils/image_save.dart';
import '../utils/share_origin.dart';
import 'image_message_bubble.dart' show voxRgbToUiImage;
import 'voice_service.dart';
import 'voice_wire.dart';

/// [image] as PNG bytes, or null when it won't encode.
Future<Uint8List?> voxImagePng(ui.Image image) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data?.buffer.asUint8List();
}

/// Saves the photo [env] carries: [image] when it's already on screen (the
/// viewer passes the view it shows), else decoded from the stored packets.
/// An AI-enhanced view is named as such and says it may invent detail, so the
/// file never passes for the photo as sent. Says so when it fails.
Future<void> saveVoxPhoto(
  BuildContext context,
  VoxVoiceEnvelope env, {
  ui.Image? image,
  bool enhanced = false,
}) async {
  final l10n = context.l10n;
  final origin = shareOriginOf(context);
  Uint8List? png;
  if (image != null) {
    png = await voxImagePng(image);
  } else {
    VoxVoiceService? service;
    try {
      service = context.read<VoxVoiceService>();
    } on ProviderNotFoundException {
      service = null;
    }
    final rgb = await service?.imageFor(env);
    if (rgb != null) {
      final decoded = await voxRgbToUiImage(rgb);
      png = await voxImagePng(decoded);
      decoded.dispose();
    }
  }
  final id = env.sessionId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
  final name = enhanced
      ? 'meshcore-photo-ai-enhanced-$id.png'
      : 'meshcore-photo-$id.png';
  final caption = env.caption.trim();
  final ok =
      png != null &&
      await savePngFile(
        png,
        name: name,
        shareText: enhanced
            ? l10n.voxPhoto_enhancedNote
            : (caption.isEmpty ? null : caption),
        sharePositionOrigin: origin,
      );
  if (!ok && context.mounted) {
    showDismissibleSnackBar(context, content: Text(l10n.voxPhoto_saveFailed));
  }
}

/// "Save photo" for a message's long-press sheet: null unless [text] is a
/// photo message that has fully arrived.
Widget? voxSavePhotoTile(
  BuildContext context,
  BuildContext sheetContext,
  String text,
) {
  final env = VoxVoiceEnvelope.tryParse(text);
  if (env == null || !env.isImage) return null;
  final VoxVoiceService service;
  try {
    service = context.read<VoxVoiceService>();
  } on ProviderNotFoundException {
    return null;
  }
  if (!service.imagesAvailable ||
      service.stateFor(env).status != VoxClipStatus.complete) {
    return null;
  }
  return ListTile(
    leading: const Icon(Icons.save_alt),
    title: Text(context.l10n.voxPhoto_save),
    onTap: () {
      Navigator.pop(sheetContext);
      saveVoxPhoto(context, env);
    },
  );
}
