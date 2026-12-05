import 'package:file_selector/file_selector.dart';
import 'dart:ui' show Rect;

import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import '../services/received_image_store.dart';
import 'platform_info.dart';

/// Saves a transcript image: a save dialog on desktop, the share sheet
/// elsewhere. Reconstructed images are named as such so the file never passes
/// for a photograph. Returns false on failure; a cancelled dialog is not one.
Future<bool> saveImagePng(
  Uint8List png,
  ReceivedImageEntry entry, {
  String? shareText,
  Rect? sharePositionOrigin,
}) {
  final name = entry.synthesized
      ? 'meshcore-ai-reconstructed-${entry.streamId}.png'
      : 'meshcore-${entry.streamId}.png';
  return savePngFile(
    png,
    name: name,
    shareText: entry.synthesized ? shareText : null,
    sharePositionOrigin: sharePositionOrigin,
  );
}

/// Saves [png] as [name]: a save dialog on desktop, the share sheet elsewhere
/// (Save Image on iOS; Photos, Files or another app on Android). [shareText]
/// goes with it where the target takes text. Returns false on failure; a
/// cancelled dialog or sheet is not one.
Future<bool> savePngFile(
  Uint8List png, {
  required String name,
  String? shareText,
  Rect? sharePositionOrigin,
}) async {
  final file = XFile.fromData(png, mimeType: 'image/png', name: name);
  try {
    if (PlatformInfo.isDesktop) {
      final location = await getSaveLocation(
        suggestedName: name,
        acceptedTypeGroups: const [
          XTypeGroup(label: 'PNG', extensions: ['png']),
        ],
      );
      if (location != null) await file.saveTo(location.path);
      return true;
    }
    final result = await SharePlus.instance.share(
      ShareParams(
        files: [file],
        fileNameOverrides: [name],
        text: shareText,
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
    return result.status != ShareResultStatus.unavailable;
  } catch (e) {
    debugPrint('image save failed: $e');
    return false;
  }
}
