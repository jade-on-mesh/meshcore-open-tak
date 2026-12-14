import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../connector/meshcore_connector.dart';
import '../connector/meshcore_protocol.dart';
import '../helpers/snack_bar_builder.dart';
import '../l10n/l10n.dart';
import '../models/radio_settings.dart';
import '../services/media_mesh.dart';
import '../services/media_mesh_find.dart';
import '../vox/voice_message_bubble.dart'
    show
        VoxAutoPlayTile,
        VoxCodec2QualityTile,
        VoxEnhanceVoiceTile,
        VoxForcedRouteTile,
        VoxMimiTile,
        VoxPushChannelTile,
        showVoxVoiceLog;
import '../vox/voice_service.dart';
import '../widgets/mediamesh_coverage_tile.dart';
import '../widgets/mesh_nav_tile.dart';
import '../widgets/mesh_ui.dart';
import 'radio_console_screen.dart';

/// The page's sections, in order, as the jump buttons at the top list them.
enum _Section { radio2, mapping, autoplay, speed, voice, tools }

/// Opens MediaMesh Settings.
Future<void> openMediaMeshSettings(
  BuildContext context,
  MeshCoreConnector connector,
) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => MediaMeshSettingsScreen(connector: connector),
  ),
);

/// MediaMesh Settings: one page, every setting on show, under six headings
/// that two rows of buttons at the top jump to. radio2 is the connected
/// radio's second LoRa profile and saves to the radio (Save radio2); the rest
/// are this phone's and apply as they change, with no radio connected too.
/// See documentation/media-mesh.md.
class MediaMeshSettingsScreen extends StatefulWidget {
  final MeshCoreConnector connector;

  const MediaMeshSettingsScreen({super.key, required this.connector});

  @override
  State<MediaMeshSettingsScreen> createState() =>
      _MediaMeshSettingsScreenState();
}

class _MediaMeshSettingsScreenState extends State<MediaMeshSettingsScreen> {
  static const _refreshEvery = Duration(seconds: 3);

  late final MediaMeshController _controller = MediaMeshController(
    widget.connector,
  );
  final _frequencyController = TextEditingController();
  MediaMeshState? _state;
  MediaMeshSettings _settings = MediaMeshSettings.defaults;
  // What the radio has, to tell unsaved radio2 changes.
  MediaMeshSettings? _saved;
  final _scroll = ScrollController();
  final _keys = {for (final s in _Section.values) s: GlobalKey()};
  _Section _current = _Section.radio2;
  Radio2Status? _status;
  TempRadio2? _temp;
  bool _frequencyInvalid = false;
  bool _frequencyOnMain = false;
  String? _conflict; // a community mesh radio2 would sit on
  bool _saving = false;
  bool _busyTemp = false;
  bool _refreshing = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    // The phone's own settings work offline; radio2 needs the radio.
    if (widget.connector.isConnected) _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _scroll.dispose();
    _frequencyController.dispose();
    super.dispose();
  }

  static bool _sameProfile(MediaMeshSettings a, MediaMeshSettings b) =>
      a.mode == b.mode &&
      a.media == b.media &&
      (a.frequencyMHz - b.frequencyMHz).abs() < 0.0005 &&
      a.bandwidth == b.bandwidth &&
      a.spreadingFactor == b.spreadingFactor &&
      a.codingRate == b.codingRate;

  bool get _dirty {
    final saved = _saved;
    if (saved == null || _saving) return false;
    return !_sameProfile(_settings, saved) ||
        double.tryParse(_frequencyController.text.trim()) == null;
  }

  /// The section whose heading was passed last, for the jump buttons.
  void _onScroll() {
    var current = _Section.radio2;
    for (final s in _Section.values) {
      final box = _keys[s]!.currentContext?.findRenderObject() as RenderBox?;
      if (box == null || !box.attached) continue;
      final top = box.localToGlobal(Offset.zero).dy;
      final listTop =
          (_listKey.currentContext?.findRenderObject() as RenderBox?)
              ?.localToGlobal(Offset.zero)
              .dy ??
          0;
      if (top - listTop <= 24) current = s;
    }
    // At the very end, the last heading may never reach the top.
    if (_scroll.hasClients &&
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 4) {
      current = _Section.values.last;
    }
    if (current != _current) setState(() => _current = current);
  }

  final _listKey = GlobalKey();

  Future<void> _jump(_Section s) async {
    final ctx = _keys[s]!.currentContext;
    if (ctx == null) return;
    setState(() => _current = s);
    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _confirmDiscard() async {
    final l10n = context.l10n;
    final choice = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(l10n.repeater_unsavedChangesTitle),
        content: Text(l10n.mediaMesh_unsavedMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(l10n.common_cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, 'discard'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogContext).colorScheme.error,
            ),
            child: Text(l10n.repeater_discardChanges),
          ),
          FilledButton(
            onPressed: _profileValid
                ? () => Navigator.pop(dialogContext, 'save')
                : null,
            child: Text(l10n.common_save),
          ),
        ],
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'save') {
      await _save();
      if (!mounted || _dirty) return;
    } else {
      setState(() => _saved = null);
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _load() async {
    final state = await _controller.load();
    if (!mounted) return;
    setState(() {
      _state = state;
      _settings = state.settings;
      _saved = state.settings;
      _status = state.status;
      _temp = state.temp;
      _frequencyController.text = _settings.frequencyMHz.toStringAsFixed(3);
    });
    _validateFrequency(_frequencyController.text); // a saved one may conflict
    if (state.support != MediaMeshSupport.none) {
      _timer = Timer.periodic(_refreshEvery, (_) => _refresh());
    }
  }

  Future<void> _refresh() async {
    if (_refreshing || _saving || _busyTemp) return;
    _refreshing = true;
    try {
      final (status, temp) = await _controller.refreshStatus();
      if (!mounted) return;
      setState(() {
        _status = status ?? _status;
        _temp = temp;
      });
    } finally {
      _refreshing = false;
    }
  }

  void _validateFrequency(String text) {
    final freq = double.tryParse(text.trim());
    var invalid = false;
    var onMain = false;
    String? conflict;
    if (freq == null || freq < 150 || freq > 960) {
      invalid = true;
    } else {
      _settings = _settings.copyWith(frequencyMHz: freq);
      onMain = sameChannelAsMain(
        _settings,
        mainFreqHz: widget.connector.currentFreqHz,
        mainBwHz: widget.connector.currentBwHz,
        mainSf: widget.connector.currentSf,
      );
      conflict = conflictingCommunityMesh(_settings);
    }
    setState(() {
      _frequencyInvalid = invalid;
      _frequencyOnMain = onMain;
      _conflict = conflict;
    });
  }

  bool get _profileValid =>
      !_frequencyInvalid && !_frequencyOnMain && _conflict == null;

  /// The preset these settings match (SF7, CR 4/5 at 250 kHz), if any. A
  /// radio2 still on the dropped 125 kHz range preset matches none.
  static Set<LoRaBandwidth> _presetOf(MediaMeshSettings s) {
    final standard =
        s.spreadingFactor == LoRaSpreadingFactor.sf7 &&
        s.codingRate == LoRaCodingRate.cr4_5;
    if (standard && s.bandwidth == LoRaBandwidth.bw250) return {s.bandwidth};
    return {};
  }

  Future<void> _save() async {
    _validateFrequency(_frequencyController.text);
    if (!_profileValid) return;
    setState(() => _saving = true);
    try {
      // Photos and voice stay on radio2: never save mediamesh.share on.
      await _controller.apply(
        _settings.shareWithMain == true
            ? _settings.copyWith(shareWithMain: false)
            : _settings,
      );
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saved = _settings;
      });
      showDismissibleSnackBar(
        context,
        content: Text(
          _settings.enabled
              ? context.l10n.mediaMesh_saved
              : context.l10n.mediaMesh_turnedOff,
        ),
      );
    } on MediaMeshException catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showDismissibleSnackBar(context, content: Text(e.message));
    }
  }

  Future<void> _temporary(int? minutes) async {
    if (minutes != null) {
      _validateFrequency(_frequencyController.text);
      if (!_profileValid) return;
    }
    setState(() => _busyTemp = true);
    try {
      if (minutes == null) {
        await _controller.stopTemporary();
      } else {
        await _controller.startTemporary(_settings, minutes);
      }
      if (!mounted) return;
      showDismissibleSnackBar(
        context,
        content: Text(
          minutes == null
              ? context.l10n.mediaMesh_tempStopped
              : context.l10n.mediaMesh_tempStarted,
        ),
      );
    } on MediaMeshException catch (e) {
      if (!mounted) return;
      showDismissibleSnackBar(context, content: Text(e.message));
    } finally {
      if (mounted) setState(() => _busyTemp = false);
    }
    await _refresh();
  }

  /// Find MediaMesh: the radio2 profile the MediaMesh here uses
  /// (media_mesh_find.dart).
  Future<void> _find() async {
    final l10n = context.l10n;
    final freq =
        double.tryParse(_frequencyController.text.trim()) ??
        _settings.frequencyMHz;
    final step = ValueNotifier<int>(-1);
    setState(() => _busyTemp = true);
    final progress = showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: Text(l10n.mediaMesh_find),
          content: ValueListenableBuilder<int>(
            valueListenable: step,
            builder: (context, i, child) => Row(
              children: [
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 3),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Text(
                    i < 0
                        ? l10n.mediaMesh_findAsking
                        : l10n.mediaMesh_findListeningOn(
                            l10n.mediaMesh_presetFast,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    MediaMeshFindResult? result;
    String? error;
    try {
      result = await MediaMeshFinder(
        widget.connector,
        _controller,
      ).run(frequencyMHz: freq, onStep: (i) => step.value = i);
    } on MediaMeshException catch (e) {
      error = e.message;
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    await progress;
    step.dispose();
    if (!mounted) return;
    setState(() => _busyTemp = false);
    unawaited(_refresh());
    if (error != null) {
      showDismissibleSnackBar(context, content: Text(error));
      return;
    }
    final r = result!;
    if (r.asked) {
      await _foundAsked(r);
      return;
    }
    final pick = r.pick;
    final presetName = l10n.mediaMesh_presetFast;
    final use = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.mediaMesh_find),
        content: Text(
          pick == null
              ? '${l10n.mediaMesh_findNone(r.frequencyMHz.toStringAsFixed(3))}\n\n'
                    '${r.repeatersAnswered > 0 ? l10n.mediaMesh_findNoneOnRadio2 : l10n.mediaMesh_findNoRepeaters}'
              : l10n.mediaMesh_findFound(presetName, r.heardOnPick),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              pick == null
                  ? MaterialLocalizations.of(ctx).okButtonLabel
                  : MaterialLocalizations.of(ctx).cancelButtonLabel,
            ),
          ),
          if (pick != null)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.mediaMesh_findUse),
            ),
        ],
      ),
    );
    if (use != true || pick == null || !mounted) return;
    final wasOff = !_settings.enabled;
    setState(() {
      _settings = _settings.copyWith(
        frequencyMHz: r.frequencyMHz,
        bandwidth: pick,
        spreadingFactor: LoRaSpreadingFactor.sf7,
        codingRate: LoRaCodingRate.cr4_5,
        mode: wasOff ? Radio2Mode.rxtx : _settings.mode,
        media: wasOff ? MediaChoice.photosAndVoice : _settings.media,
      );
      _frequencyController.text = r.frequencyMHz.toStringAsFixed(3);
    });
    await _save();
  }

  /// The repeaters answered with their radio2 profiles: list them, and offer
  /// the one most of them run.
  Future<void> _foundAsked(MediaMeshFindResult r) async {
    final l10n = context.l10n;
    final p = r.reported;
    String describe(DiscoverRadio2? d) {
      if (d == null) return l10n.mediaMesh_findNotSaid;
      if (!d.active) return l10n.mediaMesh_findRadio2Off;
      final parts = <String>[
        '${d.frequencyMHz.toStringAsFixed(3)} MHz',
        '${(d.bandwidthHz / 1000).toStringAsFixed(d.bandwidthHz % 1000 == 0 ? 0 : 2)} kHz',
        'SF${d.spreadingFactor}',
        if (d.mode == 1) l10n.mediaMesh_findListenOnly,
        if (d.temporary) l10n.mediaMesh_findTemporary,
      ];
      return parts.join(' · ');
    }

    final use = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.mediaMesh_find),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                p == null
                    ? l10n.mediaMesh_findReportedNone
                    : l10n.mediaMesh_findReported(
                        p.repeaters,
                        r.nearby.length,
                        p.label,
                      ),
              ),
              const SizedBox(height: 12),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final n in r.nearby)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.cell_tower),
                        title: Text(
                          n.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(describe(n.radio2)),
                        trailing: Text(
                          'SNR ${n.response.snr.toStringAsFixed(1)}',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(
              p == null
                  ? MaterialLocalizations.of(ctx).okButtonLabel
                  : MaterialLocalizations.of(ctx).cancelButtonLabel,
            ),
          ),
          if (p != null)
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.mediaMesh_findUse),
            ),
        ],
      ),
    );
    if (use != true || p == null || !mounted) return;
    final wasOff = !_settings.enabled;
    setState(() {
      _settings = _settings.copyWith(
        frequencyMHz: p.frequencyMHz,
        bandwidth: p.bandwidth,
        spreadingFactor: p.spreadingFactor,
        codingRate: p.codingRate,
        mode: wasOff ? Radio2Mode.rxtx : _settings.mode,
        media: wasOff ? MediaChoice.photosAndVoice : _settings.media,
      );
      _frequencyController.text = p.frequencyMHz.toStringAsFixed(3);
    });
    _validateFrequency(_frequencyController.text);
    await _save();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = _state;
    final usable = state != null && state.support != MediaMeshSupport.none;
    final connected = widget.connector.isConnected;
    final voice = context.read<VoxVoiceService>();
    final radioReady = usable && connected;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmDiscard();
      },
      child: Scaffold(
        appBar: AppBar(title: Text(l10n.mediaMesh_title), centerTitle: true),
        body: MeshSettingsTileTheme(
          child: Column(
            children: [
              _buildJumpButtons(context),
              const Divider(height: 1),
              Expanded(
                child: SingleChildScrollView(
                  key: _listKey,
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  // The rows line up with the headings and fields.
                  child: ListTileTheme.merge(
                    contentPadding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _header(_Section.radio2, l10n.mediaMesh_mode),
                        if (!connected)
                          Text(l10n.mediaMesh_connectForRadio2)
                        else if (state == null)
                          const Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (!usable)
                          _buildNoRadio2(context, state)
                        else
                          _buildForm(context, state),
                        _header(_Section.mapping, l10n.mediaMesh_mapping),
                        // Where the MediaMesh repeaters reach, as you move,
                        // and sharing points and receipts with an analyzer.
                        const MediaMeshCoverageTile(showTitle: false),
                        _header(_Section.autoplay, l10n.mediaMesh_autoplay),
                        VoxAutoPlayTile(service: voice, showPush: false),
                        _header(_Section.speed, l10n.mediaMesh_speedRouting),
                        VoxPushChannelTile(service: voice),
                        // Repair packets and closer spacing for transfers
                        // (Fast MediaMesh); off goes back to the way transfers
                        // worked before.
                        ListenableBuilder(
                          listenable: voice,
                          builder: (context, _) => SwitchListTile(
                            secondary: const Icon(Icons.speed),
                            title: Text(l10n.vox_fastMediaMeshTitle),
                            subtitle: Text(l10n.vox_fastMediaMeshSubtitle),
                            value: voice.fastMediaMesh,
                            onChanged: voice.setFastMediaMesh,
                          ),
                        ),
                        // Shorter waits, more repair packets up front and
                        // more asks, and self-mending voice pushes (Fast
                        // MediaMesh only).
                        ListenableBuilder(
                          listenable: voice,
                          builder: (context, _) => SwitchListTile(
                            secondary: const Icon(Icons.bolt),
                            title: Text(l10n.vox_evenFasterMediaMeshTitle),
                            subtitle: Text(
                              l10n.vox_evenFasterMediaMeshSubtitle,
                            ),
                            value:
                                voice.fastMediaMesh &&
                                voice.evenFasterMediaMesh,
                            onChanged: voice.fastMediaMesh
                                ? voice.setEvenFasterMediaMesh
                                : null,
                          ),
                        ),
                        // Packet spacing that learns (Fast MediaMesh only); off
                        // is the spacing as it was.
                        ListenableBuilder(
                          listenable: voice,
                          builder: (context, _) => SwitchListTile(
                            secondary: const Icon(Icons.tune),
                            title: Text(l10n.vox_adaptiveSpacingTitle),
                            subtitle: Text(l10n.vox_adaptiveSpacingSubtitle),
                            value: voice.fastMediaMesh && voice.adaptiveSpacing,
                            onChanged: voice.fastMediaMesh
                                ? voice.setAdaptiveSpacing
                                : null,
                          ),
                        ),
                        // One transfer at a time, voice first, waiting for a
                        // quiet MediaMesh (voxPickServe, voxLbtHold).
                        ListenableBuilder(
                          listenable: voice,
                          builder: (context, _) => SwitchListTile(
                            secondary: const Icon(Icons.queue),
                            title: Text(l10n.vox_sendQueueTitle),
                            subtitle: Text(l10n.vox_sendQueueSubtitle),
                            value: voice.sendQueue,
                            onChanged: voice.setSendQueue,
                          ),
                        ),
                        // Parity and repair packets (vox_fec.dart,
                        // vox_fountain.dart).
                        ListenableBuilder(
                          listenable: voice,
                          builder: (context, _) => SwitchListTile(
                            secondary: const Icon(Icons.healing),
                            title: Text(l10n.vox_errorCorrectionTitle),
                            subtitle: Text(l10n.vox_errorCorrectionSubtitle),
                            value: voice.errorCorrection,
                            onChanged: voice.setErrorCorrection,
                          ),
                        ),
                        // More parity and repair packets, sized for the
                        // loss (needs error correction).
                        ListenableBuilder(
                          listenable: voice,
                          builder: (context, _) => SwitchListTile(
                            secondary: const Icon(Icons.add_circle_outline),
                            title: Text(l10n.vox_extraParityTitle),
                            subtitle: Text(l10n.vox_extraParitySubtitle),
                            value: voice.errorCorrection && voice.extraParity,
                            onChanged: voice.errorCorrection
                                ? voice.setExtraParity
                                : null,
                          ),
                        ),
                        // Photo and voice transfers through chosen repeaters.
                        VoxForcedRouteTile(service: voice),
                        _header(_Section.voice, l10n.mediaMesh_voiceQuality),
                        VoxMimiTile(service: voice),
                        VoxEnhanceVoiceTile(service: voice),
                        VoxCodec2QualityTile(service: voice),
                        _header(_Section.tools, l10n.mediaMesh_tools),
                        if (radioReady) ..._buildTemporary(context),
                        if (radioReady)
                          ListTile(
                            leading: const Icon(Icons.terminal),
                            title: Text(l10n.mediaMesh_openConsole),
                            subtitle: Text(l10n.mediaMesh_openConsoleSubtitle),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => RadioConsoleScreen(
                                  connector: widget.connector,
                                ),
                              ),
                            ),
                          ),
                        ListTile(
                          leading: const Icon(Icons.receipt_long_outlined),
                          title: Text(l10n.mediaMesh_diagnostics),
                          subtitle: Text(l10n.mediaMesh_diagnosticsSubtitle),
                          onTap: () => showVoxVoiceLog(context, voice),
                        ),
                        // Data Audio (lib/vox/modem_sound.dart): also in App
                        // Settings.
                        ListenableBuilder(
                          listenable: voice,
                          builder: (context, _) => SwitchListTile(
                            secondary: const Icon(Icons.settings_input_antenna),
                            title: Text(l10n.vox_dataAudioTitle),
                            subtitle: Text(l10n.vox_dataAudioMediaSubtitle),
                            value: voice.dataAudio,
                            onChanged: voice.setDataAudio,
                          ),
                        ),
                        ListenableBuilder(
                          listenable: voice,
                          builder: (context, _) => voice.dataAudio
                              ? SwitchListTile(
                                  contentPadding: const EdgeInsets.only(
                                    left: 72,
                                    right: 16,
                                  ),
                                  title: Text(
                                    l10n.vox_dataAudioEveryByteTitle,
                                  ),
                                  subtitle: Text(
                                    l10n.vox_dataAudioEveryByteSubtitle,
                                  ),
                                  value: voice.dataAudioEveryByte,
                                  onChanged: voice.setDataAudioEveryByte,
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _sectionLabel(_Section s) {
    final l10n = context.l10n;
    return switch (s) {
      _Section.radio2 => l10n.mediaMesh_mode,
      _Section.mapping => l10n.mediaMesh_mapping,
      _Section.autoplay => l10n.mediaMesh_autoplay,
      _Section.speed => l10n.mediaMesh_speedRouting,
      _Section.voice => l10n.mediaMesh_voiceQuality,
      _Section.tools => l10n.mediaMesh_tools,
    };
  }

  /// Two rows of three buttons, one per section: a tap scrolls to it, and
  /// the one you're in is filled.
  Widget _buildJumpButtons(BuildContext context) {
    Widget button(_Section s) {
      final label = Text(_sectionLabel(s), textAlign: TextAlign.center);
      final style = ButtonStyle(
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 6, vertical: 10),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
      );
      return Expanded(
        child: Padding(
          padding: const EdgeInsets.all(3),
          child: s == _current
              ? FilledButton.tonal(
                  onPressed: () => _jump(s),
                  style: style,
                  child: label,
                )
              : OutlinedButton(
                  onPressed: () => _jump(s),
                  style: style,
                  child: label,
                ),
        ),
      );
    }

    const all = _Section.values;
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 6, 13, 8),
      child: Column(
        children: [
          Row(children: [for (final s in all.take(3)) button(s)]),
          Row(children: [for (final s in all.skip(3)) button(s)]),
        ],
      ),
    );
  }

  Widget _header(_Section s, String label) => KeyedSubtree(
    key: _keys[s],
    child: SectionHeader(
      label,
      padding: const EdgeInsets.fromLTRB(0, 24, 0, 8),
    ),
  );

  Widget _buildNoRadio2(BuildContext context, MediaMeshState state) {
    final l10n = context.l10n;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          state.detail != null
              ? l10n.mediaMesh_cantRun
              : l10n.mediaMesh_noFirmware,
        ),
        // What the radio actually said to `get radio2`, so a radio that has
        // radio2 but didn't answer can be told apart.
        if (state.radio2Answer case final said?) ...[
          const SizedBox(height: 12),
          Text(
            l10n.mediaMesh_radio2Answer(said),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  /// Try a radio2 profile for a while without saving it.
  List<Widget> _buildTemporary(BuildContext context) {
    final l10n = context.l10n;
    final small = Theme.of(context).textTheme.bodySmall;
    return [
      Text(
        l10n.mediaMesh_temporary,
        style: Theme.of(context).textTheme.titleSmall,
      ),
      const SizedBox(height: 4),
      Text(l10n.mediaMesh_temporaryHelp, style: small),
      const SizedBox(height: 8),
      if (_temp != null) ...[
        Text(
          l10n.mediaMesh_tempRunning(
            _temp!.frequencyMHz.toStringAsFixed(3),
            _temp!.minutesLeft,
          ),
        ),
        const SizedBox(height: 8),
      ],
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (minutes, label) in [
            (15, l10n.mediaMesh_temp15),
            (60, l10n.mediaMesh_temp60),
            (120, l10n.mediaMesh_temp120),
          ])
            OutlinedButton(
              onPressed: _busyTemp || !_profileValid
                  ? null
                  : () => _temporary(minutes),
              child: Text(label),
            ),
          if (_temp != null)
            TextButton(
              onPressed: _busyTemp ? null : () => _temporary(null),
              child: Text(l10n.mediaMesh_tempStop),
            ),
        ],
      ),
      const SizedBox(height: 8),
    ];
  }

  Widget _section(BuildContext context, String title) => Padding(
    padding: const EdgeInsets.only(top: 20, bottom: 8),
    child: Text(title, style: Theme.of(context).textTheme.titleSmall),
  );

  Widget _buildForm(BuildContext context, MediaMeshState state) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final small = theme.textTheme.bodySmall;
    final errorStyle = small?.copyWith(color: theme.colorScheme.error);
    final media = _settings.media;
    final mediaHelp = switch (media) {
      MediaChoice.photosAndVoice => l10n.mediaMesh_photosVoiceHelp,
      MediaChoice.custom => l10n.mediaMesh_customHelp,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: double.infinity,
          // Off or On (listen and send). Listen only is a console setting;
          // it selects neither, and On makes it send too.
          child: SegmentedButton<Radio2Mode>(
            showSelectedIcon: false,
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(
                value: Radio2Mode.off,
                label: Text(l10n.mediaMesh_modeOff),
              ),
              ButtonSegment(
                value: Radio2Mode.rxtx,
                label: Text(l10n.mediaMesh_modeOn),
              ),
            ],
            selected: {if (_settings.mode != Radio2Mode.rx) _settings.mode},
            onSelectionChanged: (picked) {
              if (picked.isEmpty) return;
              setState(
                () => _settings = _settings.copyWith(mode: picked.first),
              );
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _settings.mode == Radio2Mode.rx
              ? l10n.mediaMesh_listenOnlyNote
              : l10n.mediaMesh_modeOnHelp,
          style: small,
        ),
        if (state.support == MediaMeshSupport.noMediaRouting) ...[
          const SizedBox(height: 8),
          Text(l10n.mediaMesh_noMediaRouting, style: errorStyle),
        ],
        if (_settings.enabled) ...[
          _section(context, l10n.mediaMesh_sentOn),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<MediaChoice>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: MediaChoice.photosAndVoice,
                  label: Text(l10n.mediaMesh_photosVoice),
                ),
                if (state.settings.media == MediaChoice.custom)
                  ButtonSegment(
                    value: MediaChoice.custom,
                    label: Text(l10n.mediaMesh_custom),
                  ),
              ],
              selected: {media},
              onSelectionChanged: (picked) => setState(
                () => _settings = _settings.copyWith(media: picked.first),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(mediaHelp, style: small),
        ],
        const SizedBox(height: 20),
        TextField(
          controller: _frequencyController,
          onChanged: _validateFrequency,
          decoration: InputDecoration(
            labelText: l10n.mediaMesh_frequency,
            border: const OutlineInputBorder(),
            errorText: _frequencyInvalid
                ? l10n.mediaMesh_frequencyRange
                : _frequencyOnMain
                ? l10n.mediaMesh_frequencyMain
                : _conflict != null
                ? l10n.mediaMesh_conflictsWith(_conflict!)
                : null,
          ),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        ),
        const SizedBox(height: 16),
        Text(l10n.mediaMesh_preset, style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<LoRaBandwidth>(
            showSelectedIcon: false,
            emptySelectionAllowed: true,
            segments: [
              ButtonSegment(
                value: LoRaBandwidth.bw250,
                label: Text(l10n.mediaMesh_presetFast),
              ),
            ],
            selected: _presetOf(_settings),
            onSelectionChanged: (picked) {
              if (picked.isEmpty) return;
              setState(
                () => _settings = _settings.copyWith(
                  bandwidth: picked.first,
                  spreadingFactor: LoRaSpreadingFactor.sf7,
                  codingRate: LoRaCodingRate.cr4_5,
                ),
              );
              _validateFrequency(_frequencyController.text);
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(l10n.mediaMesh_presetHelp, style: small),
        const SizedBox(height: 16),
        DropdownButtonFormField<LoRaBandwidth>(
          key: ValueKey('bw-${_settings.bandwidth.name}'),
          initialValue: _settings.bandwidth,
          decoration: InputDecoration(
            labelText: l10n.settings_bandwidth,
            border: const OutlineInputBorder(),
          ),
          items: LoRaBandwidth.values
              .map((bw) => DropdownMenuItem(value: bw, child: Text(bw.label)))
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() => _settings = _settings.copyWith(bandwidth: value));
            _validateFrequency(_frequencyController.text);
          },
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<LoRaSpreadingFactor>(
          key: ValueKey('sf-${_settings.spreadingFactor.name}'),
          initialValue: _settings.spreadingFactor,
          decoration: InputDecoration(
            labelText: l10n.settings_spreadingFactor,
            border: const OutlineInputBorder(),
          ),
          items: LoRaSpreadingFactor.values
              .map((sf) => DropdownMenuItem(value: sf, child: Text(sf.label)))
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(
              () => _settings = _settings.copyWith(spreadingFactor: value),
            );
            _validateFrequency(_frequencyController.text);
          },
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<LoRaCodingRate>(
          key: ValueKey('cr-${_settings.codingRate.name}'),
          initialValue: _settings.codingRate,
          decoration: InputDecoration(
            labelText: l10n.settings_codingRate,
            border: const OutlineInputBorder(),
          ),
          items: LoRaCodingRate.values
              .map((cr) => DropdownMenuItem(value: cr, child: Text(cr.label)))
              .toList(),
          onChanged: (value) {
            if (value == null) return;
            setState(() => _settings = _settings.copyWith(codingRate: value));
          },
        ),
        const SizedBox(height: 12),
        Text(l10n.mediaMesh_footer, style: small),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.radar),
                label: Text(l10n.mediaMesh_find),
                onPressed: _saving || _busyTemp ? null : _find,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FilledButton(
                onPressed: _saving || !_profileValid || !_dirty ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.mediaMesh_saveRadio2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(l10n.mediaMesh_findHelp, style: small),
        ..._buildStatus(context, small, errorStyle),
      ],
    );
  }

  List<Widget> _buildStatus(
    BuildContext context,
    TextStyle? small,
    TextStyle? errorStyle,
  ) {
    final status = _status;
    if (status == null || status.mode == 'off') return const [];
    final l10n = context.l10n;
    return [
      _section(context, l10n.mediaMesh_status),
      Text(
        l10n.mediaMesh_packets(
          status.rx[0],
          status.rx[1],
          status.tx[0],
          status.tx[1],
        ),
        style: small,
      ),
      const SizedBox(height: 4),
      Text(
        status.switchMeasured && status.switchUs != null
            ? l10n.mediaMesh_switchTime(status.switchUs!)
            : l10n.mediaMesh_switchMeasuring,
        style: small,
      ),
      for (final warning in status.warnings) ...[
        const SizedBox(height: 4),
        Text(l10n.mediaMesh_warning(warning), style: errorStyle),
      ],
    ];
  }
}
