import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_linkify/flutter_linkify.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../helpers/coordinate_parser.dart';
import '../helpers/hashtag_parser.dart' hide HashtagLinkifier;
import '../helpers/snack_bar_builder.dart';
import '../services/alert_words_service.dart';
import '../services/app_settings_service.dart';
import '../widgets/hashtag_channel_join.dart';
import '../l10n/l10n.dart';
import '../screens/coordinate_map_screen.dart';
import '../theme/mesh_theme.dart';
import '../utils/platform_info.dart';
import '../widgets/mesh_ui.dart';
import '../widgets/right_click_menu_area.dart';

class LinkHandler {
  static TextStyle defaultLinkStyle(BuildContext context, TextStyle base) {
    final brightness = Theme.of(context).brightness;
    final orange = brightness == Brightness.dark
        ? const Color(0xFFFFB74D)
        : const Color(0xFFE65100);
    return base.copyWith(color: orange, decoration: TextDecoration.underline);
  }

  static Color _inferBackground(BuildContext context, TextStyle base) {
    final textColor = base.color;
    if (textColor != null) {
      return textColor.computeLuminance() > 0.5
          ? MeshPalette.bg2
          : Colors.white;
    }
    return Theme.of(context).colorScheme.surfaceContainerLow;
  }

  static TextStyle defaultCoordinateStyle(
    BuildContext context,
    TextStyle base, {
    Color? backgroundColor,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final effectiveBg = backgroundColor ?? _inferBackground(context, base);
    final accent = readableAccent(
      scheme.primary,
      effectiveBg,
      minContrast: 4.5,
    );
    return base.copyWith(
      color: accent,
      decoration: TextDecoration.underline,
      decorationColor: accent,
      fontWeight: FontWeight.w600,
    );
  }

  /// Returns an interactive rich-text widget (selectable on desktop) with URL,
  /// email, hashtag, and GPS coordinate detection.
  ///
  /// Hashtags use [defaultLinkStyle] and call [onHashtagTap] with the name
  /// without `#`. With no callback they stay ordinary text.
  static Widget buildLinkifyText({
    required BuildContext context,
    required String text,
    required TextStyle style,
    TextStyle? linkStyle,
    TextStyle? coordinateStyle,
    Color? backgroundColor,
    VoidCallback? onSecondaryTap,
    ValueChanged<String>? onHashtagTap,
    bool selectable = true,
  }) {
    return _InteractiveMessageText(
      text: text,
      style: style,
      linkStyle: linkStyle,
      coordinateStyle: coordinateStyle,
      backgroundColor: backgroundColor,
      onSecondaryTap: onSecondaryTap,
      onHashtagTap: onHashtagTap,
      selectable: selectable,
    );
  }

  static void openCoordinateMap(
    BuildContext context,
    CoordinateElement coordinate,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => CoordinateMapScreen(
          latitude: coordinate.latitude,
          longitude: coordinate.longitude,
          label: coordinate.text,
        ),
      ),
    );
  }

  static Future<void> copyCoordinateLocation(
    BuildContext context,
    String text,
  ) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    showDismissibleSnackBar(
      context,
      content: Text(context.l10n.coordinate_copied),
    );
  }

  static Future<void> openCoordinateInExternalMaps(
    BuildContext context,
    double latitude,
    double longitude,
  ) async {
    final uri = buildExternalMapUri(latitude, longitude);
    try {
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (context.mounted) {
          showDismissibleSnackBar(
            context,
            content: Text(context.l10n.chat_couldNotOpenLink(uri.toString())),
            backgroundColor: Theme.of(context).colorScheme.error,
          );
        }
      }
    } catch (_) {
      if (context.mounted) {
        showDismissibleSnackBar(
          context,
          content: Text(context.l10n.chat_couldNotOpenLink(uri.toString())),
          backgroundColor: Theme.of(context).colorScheme.error,
        );
      }
    }
  }

  static Future<void> showCoordinateActionSheet(
    BuildContext context,
    CoordinateElement coordinate,
  ) {
    return showMeshSheet<void>(
      context,
      builder: (sheetContext) {
        final l10n = sheetContext.l10n;
        return SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                BottomSheetHeader(
                  title: coordinate.text,
                  subtitle: l10n.chat_location,
                ),
                ListTile(
                  leading: const Icon(Icons.copy),
                  title: Text(l10n.coordinate_copyLocation),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    copyCoordinateLocation(context, coordinate.text);
                  },
                ),
                ListTile(
                  leading: const Icon(Icons.open_in_new),
                  title: Text(l10n.coordinate_openInMaps),
                  onTap: () {
                    Navigator.pop(sheetContext);
                    openCoordinateInExternalMaps(
                      context,
                      coordinate.latitude,
                      coordinate.longitude,
                    );
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// An obvious web link: written out in full with http:// or https://, to
  /// an ordinary host name (ASCII letters, digits, dots and dashes, with a
  /// dot, no punycode "xn--" look-alike) and no "user@" part that could hide
  /// where it really goes. [text] is what the message showed; [url] what
  /// opens. App Settings > Messaging > "Open web links without asking" opens
  /// these straight away; everything else (bare names like example.com,
  /// email, other schemes) still asks.
  static bool isObviousWebLink(String text, String url) {
    final shown = text.trim().toLowerCase();
    if (!shown.startsWith('http://') && !shown.startsWith('https://')) {
      return false;
    }
    final Uri uri;
    try {
      uri = Uri.parse(url);
    } catch (_) {
      return false;
    }
    if (uri.scheme != 'http' && uri.scheme != 'https') return false;
    if (uri.userInfo.isNotEmpty) return false;
    final host = uri.host.toLowerCase();
    if (!RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(host)) return false;
    if (host.split('.').any((label) => label.startsWith('xn--'))) return false;
    return true;
  }

  static Future<void> handleLinkTap(
    BuildContext context,
    String url, {
    String? text,
  }) async {
    final direct =
        context
            .read<AppSettingsService?>()
            ?.settings
            .openObviousLinksDirectly ??
        false;
    if (direct && isObviousWebLink(text ?? url, url)) {
      await _launch(context, url);
      return;
    }
    // Show confirmation dialog
    final shouldOpen = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: Text(context.l10n.chat_openLink),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.chat_openLinkConfirmation,
              style: const TextStyle(fontSize: 14),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: SelectableText(
                url,
                style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.l10n.common_cancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.l10n.chat_open),
          ),
        ],
      ),
    );

    if (shouldOpen != true) return;
    if (!context.mounted) return;
    await _launch(context, url);
  }

  static Future<void> _launch(BuildContext context, String url) async {
    try {
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        if (context.mounted) {
          showDismissibleSnackBar(
            context,
            content: Text(context.l10n.chat_couldNotOpenLink(url)),
            backgroundColor: Colors.red,
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        showDismissibleSnackBar(
          context,
          content: Text(context.l10n.chat_invalidLink),
          backgroundColor: Colors.red,
        );
      }
    }
  }
}

/// Extends [TapGestureRecognizer] so Flutter's paragraph/editable semantics
/// recognize it as a tappable link while also forwarding pointers to an owned
/// [LongPressGestureRecognizer] in the same gesture arena.
/// An `@[Name]` mention inside message text, shown as `@Name`.
class _MentionElement extends LinkifyElement {
  _MentionElement(String name) : super('@$name');
}

/// Turns `@[Name]` in plain text runs into [_MentionElement]s, the way the
/// official MeshCore app shows mentions.
class _MentionLinkifier extends Linkifier {
  const _MentionLinkifier();

  static final _pattern = RegExp(r'@\[([^\]\n]{1,64})\]');

  @override
  List<LinkifyElement> parse(
    List<LinkifyElement> elements,
    LinkifyOptions options,
  ) {
    final out = <LinkifyElement>[];
    for (final e in elements) {
      if (e is! TextElement) {
        out.add(e);
        continue;
      }
      var last = 0;
      for (final m in _pattern.allMatches(e.text)) {
        if (m.start > last)
          out.add(TextElement(e.text.substring(last, m.start)));
        out.add(_MentionElement(m.group(1)!));
        last = m.end;
      }
      if (last < e.text.length) out.add(TextElement(e.text.substring(last)));
    }
    return out;
  }
}

class _CoordinateGestureRecognizer extends TapGestureRecognizer {
  final LongPressGestureRecognizer _longPress;

  _CoordinateGestureRecognizer({
    required VoidCallback onTap,
    required VoidCallback onLongPress,
  }) : _longPress = LongPressGestureRecognizer()..onLongPress = onLongPress {
    this.onTap = onTap;
  }

  @override
  void addPointer(PointerDownEvent event) {
    super.addPointer(event);
    _longPress.addPointer(event);
  }

  @override
  void dispose() {
    _longPress.dispose();
    super.dispose();
  }
}

class _InteractiveMessageText extends StatefulWidget {
  final String text;
  final TextStyle style;
  final TextStyle? linkStyle;
  final TextStyle? coordinateStyle;
  final Color? backgroundColor;
  final VoidCallback? onSecondaryTap;
  final ValueChanged<String>? onHashtagTap;
  final bool selectable;

  const _InteractiveMessageText({
    required this.text,
    required this.style,
    this.linkStyle,
    this.coordinateStyle,
    this.backgroundColor,
    this.onSecondaryTap,
    this.onHashtagTap,
    this.selectable = true,
  });

  @override
  State<_InteractiveMessageText> createState() =>
      _InteractiveMessageTextState();
}

class _InteractiveMessageTextState extends State<_InteractiveMessageText> {
  late List<({LinkifyElement element, GestureRecognizer? recognizer})> _items;
  bool _hasSelection = false;
  bool _rightPress = false;
  int? _menuPointer;
  FocusNode? _focusNode;
  TextSpan? _lastSpan;

  @override
  void initState() {
    super.initState();
    _rebuildItems();
  }

  @override
  void didUpdateWidget(covariant _InteractiveMessageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.text != widget.text) {
      _disposeRecognizers();
      _rebuildItems();
    }
  }

  @override
  void dispose() {
    _disposeRecognizers();
    _focusNode?.dispose();
    super.dispose();
  }

  // SelectableText clears its selection on focus loss without calling
  // onSelectionChanged.
  void _handleFocusChanged() {
    if (!_focusNode!.hasFocus &&
        SchedulerBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      _hasSelection = false;
    }
  }

  void _disposeRecognizers() {
    for (final item in _items) {
      item.recognizer?.dispose();
    }
    _items = const [];
  }

  void _rebuildItems() {
    // MeshCore Open TAK: a #hashtag opens (or adds) that hashtag channel.
    final elements = const _MentionLinkifier().parse(
      const HashtagLinkifier().parse(
        CoordinateParser.linkifyWithCoordinates(widget.text),
        CoordinateParser.linkifyOptions,
      ),
      CoordinateParser.linkifyOptions,
    );
    _items = [
      for (final element in elements)
        (element: element, recognizer: _createRecognizer(element)),
    ];
  }

  GestureRecognizer? _createRecognizer(LinkifyElement element) {
    if (element is CoordinateElement) {
      return _CoordinateGestureRecognizer(
        onTap: () {
          if (!mounted) return;
          LinkHandler.openCoordinateMap(context, element);
        },
        onLongPress: () {
          if (!mounted) return;
          LinkHandler.showCoordinateActionSheet(context, element);
        },
      );
    }
    if (element is HashtagElement) {
      return TapGestureRecognizer()
        ..onTap = () {
          if (!mounted) return;
          widget.onHashtagTap?.call(element.tag);
        };
    }
    if (element is LinkableElement) {
      return TapGestureRecognizer()
        ..onTap = () {
          if (!mounted) return;
          if (element.url.startsWith(hashtagLinkScheme)) {
            openOrJoinHashtagChannel(
              context,
              element.url.substring(hashtagLinkScheme.length),
            );
            return;
          }
          LinkHandler.handleLinkTap(context, element.url, text: element.text);
        };
    }
    return null;
  }

  InlineSpan _buildElementSpan(
    ({LinkifyElement element, GestureRecognizer? recognizer}) item,
    TextStyle effectiveLinkStyle,
    TextStyle effectiveCoordinateStyle,
  ) {
    final element = item.element;
    if (element is _MentionElement) {
      return TextSpan(
        text: element.text,
        style: effectiveLinkStyle.copyWith(
          fontWeight: FontWeight.w600,
          decoration: TextDecoration.none,
        ),
      );
    }
    if (element is CoordinateElement) {
      return TextSpan(
        text: element.text,
        style: effectiveCoordinateStyle,
        recognizer: item.recognizer,
        mouseCursor: SystemMouseCursors.click,
      );
    }
    if (element is HashtagElement) {
      final tappable = widget.onHashtagTap != null;
      return TextSpan(
        text: element.text,
        style: tappable ? effectiveLinkStyle : widget.style,
        recognizer: tappable ? item.recognizer : null,
        mouseCursor: tappable ? SystemMouseCursors.click : null,
      );
    }
    if (element is LinkableElement) {
      return TextSpan(
        text: element.text,
        style: effectiveLinkStyle,
        recognizer: item.recognizer,
        mouseCursor: SystemMouseCursors.click,
      );
    }
    return _highlighted(element.text);
  }

  /// [text] with any alert word (AlertWordHighlight above) marked in white
  /// on the alert blue.
  InlineSpan _highlighted(String text) {
    final pattern = AlertWordHighlight.of(context);
    if (pattern == null) return TextSpan(text: text, style: widget.style);
    final spans = <InlineSpan>[];
    var at = 0;
    for (final m in pattern.allMatches(text)) {
      if (m.start > at) spans.add(TextSpan(text: text.substring(at, m.start)));
      spans.add(
        TextSpan(
          text: m[0],
          style: const TextStyle(
            color: Colors.white,
            backgroundColor: alertBadgeColor,
            fontWeight: FontWeight.w700,
          ),
        ),
      );
      at = m.end;
    }
    if (spans.isEmpty) return TextSpan(text: text, style: widget.style);
    if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
    return TextSpan(style: widget.style, children: spans);
  }

  @override
  Widget build(BuildContext context) {
    final effectiveLinkStyle =
        widget.linkStyle ?? LinkHandler.defaultLinkStyle(context, widget.style);
    final effectiveCoordinateStyle =
        widget.coordinateStyle ??
        LinkHandler.defaultCoordinateStyle(
          context,
          widget.style,
          backgroundColor: widget.backgroundColor,
        );
    final span = TextSpan(
      style: widget.style,
      children: [
        for (final item in _items)
          _buildElementSpan(item, effectiveLinkStyle, effectiveCoordinateStyle),
      ],
    );

    // SelectableText drops its selection when the span changes, without
    // calling onSelectionChanged.
    if (PlatformInfo.isDesktopBrowser && span != _lastSpan) {
      _lastSpan = span;
      _hasSelection = false;
    }

    if (widget.selectable && PlatformInfo.usesDesktopInput) {
      // In a desktop browser the right-click opens the message sheet, and the
      // text's own Copy toolbar would cover it; with text selected, it keeps
      // the browser menu, to copy it.
      final selectable = PlatformInfo.isDesktopBrowser
          ? SelectableText.rich(
              span,
              contextMenuBuilder: null,
              focusNode: _focusNode ??= FocusNode(skipTraversal: true)
                ..addListener(_handleFocusChanged),
              onSelectionChanged: (selection, cause) {
                // A right-click selects the word under it; that alone does
                // not count.
                if (_rightPress &&
                    cause == SelectionChangedCause.tap &&
                    !selection.isCollapsed) {
                  return;
                }
                _hasSelection = !selection.isCollapsed;
              },
            )
          : SelectableText.rich(span);
      if (widget.onSecondaryTap == null) return selectable;
      return Listener(
        onPointerDown: (event) {
          _rightPress = event.buttons & kSecondaryMouseButton != 0;
          if (_rightPress && _hasSelection) {
            RightClickMenuArea.keepBrowserMenu();
          }
          _menuPointer = _rightPress && !_hasSelection ? event.pointer : null;
        },
        // Opened on release: the text takes focus when the button goes up,
        // so a sheet opened on press would lose it and Escape would not
        // close it.
        onPointerUp: (event) {
          if (event.pointer == _menuPointer) widget.onSecondaryTap?.call();
        },
        behavior: HitTestBehavior.translucent,
        child: selectable,
      );
    }

    return Text.rich(span);
  }
}
