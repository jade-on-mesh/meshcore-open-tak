import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/companion_firmware_inspector.dart';
import 'companion_update_screen.dart';

import '../build_info.dart';
import '../connector/meshcore_connector.dart';
import '../l10n/l10n.dart';
import '../services/app_update_service.dart';
import '../sound/sound_link_screen.dart';
import '../widgets/app_update_ui.dart';
import '../helpers/firmware_identity.dart';
import '../helpers/snack_bar_builder.dart';
import '../widgets/confirm_clear_dialog.dart';
import '../widgets/mesh_nav_tile.dart';
import '../widgets/adaptive_app_bar_title.dart';
import '../widgets/mesh_ui.dart';
import 'media_mesh_settings_screen.dart';
import 'about_screen.dart';
import 'app_settings_screen.dart';
import 'contact_settings_screen.dart';
import 'device_info_screen.dart';
import 'location_settings_screen.dart';
import 'node_name_screen.dart';
import 'privacy_settings_screen.dart';
import 'radio_settings_screen.dart';
import 'app_debug_log_screen.dart';
import 'message_filter_settings_screen.dart';
import 'ble_debug_log_screen.dart';
import '../widgets/radio_stats_entry.dart';
import 'telemetry_screen.dart';
import '../widgets/sync_progress_overlay.dart';
import 'radio_import_flow.dart';
import 'region_management_screen.dart';
import '../widgets/model_download_progress.dart';
import 'backup_create_screen.dart';
import 'backup_restore_screen.dart';
import 'export_screen.dart';
import '../utils/radio_actions.dart';
import '../utils/radio_guard.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  // Radio actions in progress: the app bar, plus the row spinner while a
  // reply is awaited.
  bool _refreshingContacts = false;
  bool _rebooting = false;
  bool _syncingTime = false;
  String _appVersion = '';

  @override
  void initState() {
    super.initState();
    loadAppVersionLabel().then((version) {
      if (mounted) setState(() => _appVersion = version);
    });
  }

  void _push(BuildContext context, Widget page) {
    Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page));
  }

  /// App version plus the release it was built as (see build_info.dart), e.g.
  /// "9.5.0-tak BETA · build 1234 · 22 Oct 2026 · a1b2c3d". The OTP patch id
  /// is on the OTP Pad screen.
  String get _appVersionWithBuild =>
      _appVersion.isEmpty ? '' : '$_appVersion  ·  ${appReleaseInfo()}';

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      appBar: AppBar(
        // A plain title: AppBarTitle fills the bar and stays left-aligned.
        title: AdaptiveAppBarTitle(l10n.settings_title),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(MeshProgressBar.height),
          child: Consumer<MeshCoreConnector>(
            builder: (context, connector, _) => SyncProgressAppBarBottom(
              busy:
                  _rebooting || _syncingTime || connector.isDeletingAllContacts,
              busyValue: connector.deleteAllContactsProgress,
            ),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        // Each card selects only the connector fields it renders, so the
        // frequent unrelated connector notifications (frames, contacts,
        // messages) do not rebuild the whole settings list.
        child: ListView(
          padding: const EdgeInsets.fromLTRB(0, 8, 0, 24),
          children: [
            // A model being fetched in the background, with its progress.
            const ModelDownloadProgress(),
            // IDENTITY section
            SectionHeader(l10n.settings_deviceInfo),
            MeshCard(
              padding: EdgeInsets.zero,
              child: _selectConnector(
                (c) => (
                  c.isConnected,
                  c.deviceDisplayName,
                  c.lastRadioName,
                  c.lastRadio?.savedAt,
                  c.lastRadio?.transport,
                  c.activeTransport,
                ),
                (context, connector) =>
                    DeviceInfoSettingsRow(connector: connector),
              ),
            ),
            // Firmware update for the connected radio (ported from
            // mikecarper/meshcore-open): Bluetooth DFU or Wi-Fi OTA.
            const MeshCard(
              padding: EdgeInsets.zero,
              child: _CompanionUpdateTile(),
            ),

            // NODE section
            SectionHeader(l10n.settings_nodeSettings),
            MeshCard(
              padding: EdgeInsets.zero,
              child: _selectConnector(
                (c) => (
                  c.isConnected,
                  c.selfName,
                  c.supportsCompanionRadioStats,
                  c.firmwareVerCode,
                  c.pathHashByteWidth,
                ),
                _buildNodeCardContent,
              ),
            ),

            // LOCATION section
            SectionHeader(l10n.settings_location),
            MeshCard(
              padding: EdgeInsets.zero,
              child: _selectConnector(
                (c) => c.isConnected,
                _buildLocationCardContent,
              ),
            ),

            // APP SETTINGS
            SectionHeader(l10n.settings_appSettings),
            MeshCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  MeshNavTile(
                    icon: Icons.settings_outlined,
                    title: l10n.settings_appSettings,
                    subtitle: l10n.settings_appSettingsSubtitle,
                    onTap: () => _push(context, const AppSettingsScreen()),
                  ),
                  const Divider(height: 1, indent: 16),
                  MeshNavTile(
                    icon: Icons.filter_alt_outlined,
                    title: l10n.messageFilter_title,
                    subtitle: l10n.messageFilter_settingsSubtitle,
                    onTap: () =>
                        _push(context, const MessageFilterSettingsScreen()),
                  ),
                ],
              ),
            ),

            // ACTIONS section
            SectionHeader(l10n.settings_actions),
            MeshCard(
              padding: EdgeInsets.zero,
              child: _selectConnector(
                (c) => (
                  c.isConnected,
                  c.isDeletingAllContacts,
                  c.deleteAllContactsDone,
                  c.deleteAllContactsTotal,
                ),
                _buildActionsCardContent,
              ),
            ),

            // IMPORT section: another app's or firmware's identity,
            // channels and contacts onto this radio.
            SectionHeader(l10n.radioImport_title),
            MeshCard(
              padding: EdgeInsets.zero,
              child: _selectConnector(
                (c) => c.isConnected,
                (context, connector) => MeshNavTile(
                  icon: Icons.upload_file_outlined,
                  title: l10n.radioImport_tile,
                  subtitle: l10n.radioImport_tileSubtitle,
                  subtitleMaxLines: 4,
                  onTap: connector.isConnected
                      ? () => runRadioImport(context, connector)
                      : null,
                ),
              ),
            ),

            // BACKUP AND RESTORE
            SectionHeader(l10n.backupRestore_title),
            MeshCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  MeshNavTile(
                    icon: Icons.save_outlined,
                    title: l10n.backupRestore_backup,
                    subtitle: l10n.backupRestore_backupSubtitle,
                    onTap: () => _push(context, const BackupCreateScreen()),
                  ),
                  const Divider(height: 1, indent: 16),
                  MeshNavTile(
                    icon: Icons.restore_page_outlined,
                    title: l10n.backupRestore_restoreTitle,
                    subtitle: l10n.backupRestore_restoreSubtitle,
                    onTap: () => _push(context, const BackupRestoreScreen()),
                  ),
                  const Divider(height: 1, indent: 16),
                  MeshNavTile(
                    // Outlined form of the theme export icon.
                    icon: Icons.ios_share_outlined,
                    title: l10n.settings_exportData,
                    subtitle: l10n.settings_exportSubtitle,
                    onTap: () => _push(context, const ExportScreen()),
                  ),
                ],
              ),
            ),

            // DEBUG section
            SectionHeader(l10n.settings_debug),
            MeshCard(
              padding: EdgeInsets.zero,
              child: _buildDebugCardContent(context),
            ),

            // ABOUT
            SectionHeader(l10n.settings_about),
            MeshCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  if (AppUpdateService.instance.supported) ...[
                    ListenableBuilder(
                      listenable: AppUpdateService.instance,
                      builder: (context, _) {
                        final updates = AppUpdateService.instance;
                        final latest = updates.latest;
                        return MeshNavTile(
                          icon: Icons.system_update,
                          iconColor: updates.updateAvailable
                              ? Theme.of(context).colorScheme.primary
                              : null,
                          trailing: UpdateDot(
                            child: Icon(
                              Icons.chevron_right,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                          title: l10n.appUpdate_settingsTile,
                          subtitle: updates.updateAvailable && latest != null
                              ? l10n.appUpdate_available(
                                  latest.version,
                                  latest.build,
                                )
                              : updates.status == AppUpdateStatus.checking
                              ? l10n.appUpdate_checking
                              : updates.checkFailed
                              ? l10n.appUpdate_checkFailedHeadline
                              : latest != null
                              ? l10n.appUpdate_upToDate
                              : l10n.appUpdate_notChecked,
                          onTap: () => showAppUpdateDialog(context),
                        );
                      },
                    ),
                    const Divider(height: 1, indent: 16),
                  ],
                  MeshNavTile(
                    icon: Icons.info_outline,
                    title: l10n.settings_aboutTheApp,
                    subtitle: l10n.settings_aboutVersion(
                      _appVersion.isEmpty
                          ? l10n.common_loading
                          : _appVersionWithBuild,
                    ),
                    onTap: () => _push(context, const AboutScreen()),
                  ),
                  const Divider(height: 1, indent: 16),
                  _selectConnector(
                    (c) => (
                      c.isConnected,
                      c.firmwareVersionString,
                      c.manufacturerName,
                    ),
                    (context, c) {
                      final fw = c.isConnected
                          ? FirmwareIdentity.fromVersionString(
                              c.firmwareVersionString,
                            )
                          : null;
                      return MeshNavTile(
                        icon: Icons.memory,
                        title: l10n.settings_aboutRadioFirmware,
                        subtitle: !c.isConnected
                            ? l10n.settings_aboutRadioNotConnected
                            : fw == null
                            ? l10n.common_loading
                            : c.manufacturerName == null
                            ? fw.label
                            : l10n.settings_aboutRadioFirmwareOn(
                                fw.label,
                                c.manufacturerName!,
                              ),
                        onTap: () => _push(context, const AboutScreen()),
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Rebuilds [builder] only when [selector]'s value changes (records compare
  /// field by field) or when this screen itself rebuilds.
  Widget _selectConnector<T>(
    T Function(MeshCoreConnector connector) selector,
    Widget Function(BuildContext context, MeshCoreConnector connector) builder,
  ) {
    return Selector<MeshCoreConnector, T>(
      selector: (_, connector) => selector(connector),
      builder: (context, _, _) =>
          builder(context, context.read<MeshCoreConnector>()),
    );
  }

  /// Guards a radio command: returns false (after telling the user) when the
  /// radio is not connected, because the connector silently ignores commands
  /// sent while disconnected and a success message would be a lie.
  bool _ensureConnected(BuildContext context, MeshCoreConnector connector) =>
      ensureRadioConnected(context);

  Widget _buildNodeCardContent(
    BuildContext context,
    MeshCoreConnector connector,
  ) {
    final l10n = context.l10n;
    final connected = connector.isConnected;
    final offline = l10n.settings_requiresConnection;
    return Column(
      children: [
        MeshNavTile(
          icon: Icons.person_outline,
          title: l10n.settings_infoName,
          subtitle: connected
              ? connector.selfName ?? l10n.settings_nodeNameNotSet
              : offline,
          onTap: connected
              ? () => _push(context, const NodeNameScreen())
              : null,
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.radio,
          title: l10n.settings_radioSettings,
          subtitle: connected ? l10n.settings_radioSettingsSubtitle : offline,
          onTap: connected
              ? () => _push(context, RadioSettingsScreen(connector: connector))
              : null,
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.perm_media_outlined,
          title: l10n.mediaMesh_title,
          // Opens offline too: the phone's photo and voice settings are in
          // it; radio2 waits for a radio.
          subtitle: l10n.mediaMesh_settingsSubtitle,
          onTap: () => openMediaMeshSettings(context, connector),
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.graphic_eq,
          title: l10n.sound_title,
          subtitle: l10n.sound_settingsSubtitle,
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SoundLinkScreen()),
          ),
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.landscape,
          title: l10n.settings_regionSettings,
          subtitle: l10n.settings_regionSettingsSubtitle,
          onTap: () => pushRegionManagementScreen(context),
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.sensors_outlined,
          title: l10n.radioStats_settingsTile,
          subtitle: !connected
              ? offline
              : !connector.supportsCompanionRadioStats
              ? l10n.settings_requiresFirmware('v1.10')
              : l10n.radioStats_settingsSubtitle,
          onTap: connector.isConnected && connector.supportsCompanionRadioStats
              ? () => pushCompanionRadioStatsScreen(context)
              : null,
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.thermostat_outlined,
          title: l10n.contact_telemetry,
          subtitle: connected ? l10n.repeater_telemetrySubtitle : offline,
          onTap: connector.isConnected
              ? () => pushSelfTelemetryScreen(context)
              : null,
        ),
      ],
    );
  }

  Widget _buildLocationCardContent(
    BuildContext context,
    MeshCoreConnector connector,
  ) {
    final l10n = context.l10n;
    final connected = connector.isConnected;
    final offline = l10n.settings_requiresConnection;
    return Column(
      children: [
        MeshNavTile(
          icon: Icons.location_on_outlined,
          title: l10n.settings_location,
          subtitle: connected ? l10n.settings_locationSubtitle : offline,
          onTap: connected
              ? () => _push(context, const LocationSettingsScreen())
              : null,
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.group_add_outlined,
          title: l10n.settings_contactSettings,
          subtitle: connected ? l10n.settings_contactSettingsSubtitle : offline,
          onTap: connected
              ? () => _push(context, const ContactSettingsScreen())
              : null,
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.visibility_off_outlined,
          title: l10n.settings_privacy,
          subtitle: connected ? l10n.settings_privacySubtitle : offline,
          onTap: connected
              ? () => _push(context, const PrivacySettingsScreen())
              : null,
        ),
      ],
    );
  }

  Widget _buildActionsCardContent(
    BuildContext context,
    MeshCoreConnector connector,
  ) {
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;
    final connected = connector.isConnected;
    final offline = l10n.settings_requiresConnection;
    return Column(
      children: [
        MeshNavTile(
          icon: Icons.sync,
          title: l10n.settings_syncTime,
          subtitle: connected ? l10n.settings_syncTimeSubtitle : offline,
          onTap: connected ? () => _syncTime(context, connector) : null,
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.refresh,
          title: l10n.settings_refreshContacts,
          subtitle: connected ? l10n.settings_refreshContactsSubtitle : offline,
          busy: _refreshingContacts && connected,
          onTap: connected ? () => _refreshContacts(context, connector) : null,
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.restart_alt,
          title: l10n.settings_rebootDevice,
          subtitle: connected ? l10n.settings_rebootDeviceSubtitle : offline,
          titleColor: connected ? scheme.tertiary : null,
          iconColor: connected ? scheme.tertiary : null,
          busy: _rebooting && connected,
          onTap: connected ? () => _confirmReboot(context, connector) : null,
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.delete_outline,
          title: l10n.settings_deleteAllPaths,
          subtitle: l10n.settings_deleteAllPathsSubtitle,
          titleColor: scheme.error,
          iconColor: scheme.error,
          onTap: () => _confirmDeleteAllPaths(context, connector),
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.group_remove_outlined,
          title: l10n.settings_deleteAllContacts,
          subtitle: !connected
              ? offline
              : connector.isDeletingAllContacts &&
                    connector.deleteAllContactsTotal > 0
              ? l10n.settings_deleteAllContactsProgress(
                  connector.deleteAllContactsDone,
                  connector.deleteAllContactsTotal,
                )
              : l10n.settings_deleteAllContactsSubtitle,
          titleColor: connected ? scheme.error : null,
          iconColor: connected ? scheme.error : null,
          busy: connector.isDeletingAllContacts && connected,
          onTap: connected
              ? () => _confirmDeleteAllContacts(context, connector)
              : null,
        ),
      ],
    );
  }

  Widget _buildDebugCardContent(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      children: [
        MeshNavTile(
          icon: Icons.bluetooth_outlined,
          title: l10n.settings_companionDebugLog,
          subtitle: l10n.settings_companionDebugLogSubtitle,
          onTap: () => _push(context, const BleDebugLogScreen()),
        ),
        const Divider(height: 1, indent: 16),
        MeshNavTile(
          icon: Icons.code_outlined,
          title: l10n.settings_appDebugLog,
          subtitle: l10n.settings_appDebugLogSubtitle,
          onTap: () => _push(context, const AppDebugLogScreen()),
        ),
      ],
    );
  }

  Future<void> _syncTime(
    BuildContext context,
    MeshCoreConnector connector,
  ) async {
    if (!_ensureConnected(context, connector)) return;
    // The top bar shows the time going to the radio; no reply is awaited.
    setState(() => _syncingTime = true);
    await syncRadioTime(context, connector);
    // However fast the send, let a frame draw the bar first.
    await WidgetsBinding.instance.endOfFrame;
    if (mounted) setState(() => _syncingTime = false);
  }

  Future<void> _refreshContacts(
    BuildContext context,
    MeshCoreConnector connector,
  ) async {
    final l10n = context.l10n;
    if (!_ensureConnected(context, connector)) return;
    setState(() => _refreshingContacts = true);
    try {
      await connector.getContacts();
      // END_OF_CONTACTS sets hasLoadedContacts; a stalled sync ends without.
      await waitForConnector(connector, () => !connector.isLoadingContacts);
    } catch (e) {
      if (context.mounted) {
        showDismissibleSnackBar(
          context,
          content: Text(l10n.settings_error(e.toString())),
        );
      }
      return;
    } finally {
      if (mounted) setState(() => _refreshingContacts = false);
    }
    if (!context.mounted || !connector.isConnected) return;
    showDismissibleSnackBar(
      context,
      content: Text(
        connector.hasLoadedContacts
            ? l10n.settings_contactsRefreshed
            : l10n.settings_radioNoReply,
      ),
    );
  }

  Future<void> _confirmDeleteAllPaths(
    BuildContext context,
    MeshCoreConnector connector,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmClearDialog(
      context,
      title: l10n.settings_deleteAllPaths,
      message: l10n.settings_deleteAllPathsSubtitle,
      confirmLabel: l10n.common_deleteAll,
    );
    if (!confirmed || !context.mounted) return;
    connector.deleteAllPaths();
    showDismissibleSnackBar(
      context,
      content: Text(l10n.settings_allPathsDeleted),
    );
  }

  Future<void> _confirmDeleteAllContacts(
    BuildContext context,
    MeshCoreConnector connector,
  ) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmClearDialog(
      context,
      title: l10n.settings_deleteAllContacts,
      message: l10n.settings_deleteAllContactsConfirm,
      confirmLabel: l10n.common_deleteAll,
    );
    if (!confirmed || !context.mounted) return;
    if (!_ensureConnected(context, connector)) return;
    try {
      final removed = await connector.deleteAllContacts();
      if (!context.mounted) return;
      showDismissibleSnackBar(
        context,
        content: Text(l10n.settings_allContactsDeleted(removed)),
      );
    } catch (e) {
      if (!context.mounted) return;
      showDismissibleSnackBar(
        context,
        content: Text(l10n.settings_error(e.toString())),
      );
    }
  }

  Future<void> _confirmReboot(
    BuildContext context,
    MeshCoreConnector connector,
  ) async {
    if (!await confirmRadioReboot(context, connector) || !mounted) return;
    // No reply comes; busy until the radio drops off, at most 15 s.
    setState(() => _rebooting = true);
    await waitForConnector(
      connector,
      () => !connector.isConnected,
      timeout: const Duration(seconds: 15),
    );
    if (mounted) setState(() => _rebooting = false);
  }
}

/// "Update Companion": says which update method the connected radio's board
/// takes (asked once per connection with the local `board` command).
class _CompanionUpdateTile extends StatefulWidget {
  const _CompanionUpdateTile();

  @override
  State<_CompanionUpdateTile> createState() => _CompanionUpdateTileState();
}

class _CompanionUpdateTileState extends State<_CompanionUpdateTile> {
  MeshCoreConnector? _connector;
  Future<String?>? _board;

  Future<String?> _readBoard(MeshCoreConnector connector) async {
    // The review radio has no CLI; asking would only wait for the timeout.
    if (connector.isReviewMode) return connector.manufacturerName;
    try {
      return await connector.executeLocalCliCommand('board');
    } catch (_) {
      return connector.manufacturerName;
    }
  }

  @override
  Widget build(BuildContext context) {
    final connector = context.read<MeshCoreConnector>();
    final connected = context.select<MeshCoreConnector, bool>(
      (c) => c.isConnected,
    );
    if (!connected) {
      _connector = null;
      _board = null;
    } else if (_connector != connector || _board == null) {
      _connector = connector;
      _board = _readBoard(connector);
    }
    return FutureBuilder<String?>(
      future: _board,
      builder: (context, snapshot) {
        final board = snapshot.data ?? connector.manufacturerName;
        final format = CompanionFirmwareInspector.updateExtensionForBoard(
          board,
        );
        // The board's name, when there is one: the update screen shows it, so
        // this never claims a board it names there wasn't identified.
        final named =
            board != null &&
                board.trim().isNotEmpty &&
                !board.trim().toLowerCase().startsWith('unknown')
            ? board.trim()
            : null;
        final method = switch (format) {
          'zip' => '${named != null ? '$named · ' : ''}Bluetooth DFU (.zip)',
          'bin' => '${named != null ? '$named · ' : ''}Wi-Fi OTA (.bin)',
          _ =>
            connected
                ? snapshot.connectionState == ConnectionState.done
                      ? named == null
                            ? 'Board not identified - check update screen'
                            : CompanionFirmwareInspector.isWiredOnlyBoard(board)
                            ? '$named · needs a wired installer'
                            : '$named · choose the firmware file on the update screen'
                      : 'Detecting update method...'
                : 'Connect to identify the update method',
        };
        return MeshNavTile(
          icon: Icons.system_update_alt,
          title: 'Update Companion',
          subtitle: method,
          onTap: connected
              ? () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const CompanionUpdateScreen(),
                  ),
                )
              : null,
        );
      },
    );
  }
}
