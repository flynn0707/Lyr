import 'dart:async';

import 'package:flutter/material.dart';

import '../../config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../data/sources/content_source.dart';
import '../../models/subsonic_config.dart';
import '../../state/app_scope.dart';
import '../../state/app_services.dart';
import '../../state/update_controller.dart';
import '../widgets/update_dialog.dart';
import '../player/equalizer_sheet.dart';

class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  Future<void> _confirmClearHistory(BuildContext context, AppServices services) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Clear listening history?'),
        content: const Text('This removes every song, station and episode from your "Recently played" list.'),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Clear')),
        ],
      ),
    );
    if (confirmed == true) await services.library.clearHistory();
  }

  String _subsonicSubtitle(SubsonicConfig? config) {
    if (config == null || !config.isComplete) {
      return 'Not connected · Navidrome, Gonic, Airsonic, Nextcloud Music and more';
    }
    return '${config.serverUrl.trim()} · ${config.username.trim()}';
  }

  String _updateSubtitle(UpdateController updates) {
    return switch (updates.status) {
      UpdateStatus.checking => 'Checking for updates…',
      UpdateStatus.available => 'A new version is ready to download',
      UpdateStatus.downloading =>
        'Downloading… ${(updates.progress * 100).clamp(0, 100).toStringAsFixed(0)}%',
      UpdateStatus.readyToInstall => 'The Android installer is open',
      UpdateStatus.upToDate => 'You are on the latest version',
      UpdateStatus.error => updates.errorMessage ?? 'Could not check for updates',
      UpdateStatus.unsupported =>
        updates.errorMessage ?? 'Updates are delivered automatically on the web',
      UpdateStatus.idle => updates.canCheck
          ? 'Checks for signed updates once a day'
          : 'Not available in this build',
    };
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.read(context);
    final settings = services.settings;
    final updates = services.updates;
    final library = services.library;

    return SafeArea(
      bottom: false,
      child: ListenableBuilder(
        listenable: Listenable.merge([settings, updates, library]),
        builder: (context, _) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                child: Text(
                  'Settings',
                  style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              _SectionCard(
                title: 'Appearance',
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Theme',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: double.infinity,
                          child: SegmentedButton<ThemeMode>(
                            showSelectedIcon: false,
                            segments: const [
                              ButtonSegment(
                                value: ThemeMode.system,
                                label: Text('System'),
                                icon: Icon(Icons.brightness_auto_rounded),
                              ),
                              ButtonSegment(
                                value: ThemeMode.light,
                                label: Text('Light'),
                                icon: Icon(Icons.light_mode_rounded),
                              ),
                              ButtonSegment(
                                value: ThemeMode.dark,
                                label: Text('Dark'),
                                icon: Icon(Icons.dark_mode_rounded),
                              ),
                            ],
                            selected: {settings.themeMode},
                            onSelectionChanged: (selection) => settings.setThemeMode(selection.first),
                          ),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Accent colour',
                          style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 12,
                          runSpacing: 10,
                          children: [
                            for (var i = 0; i < accentChoices.length; i++)
                              _AccentDot(
                                choice: accentChoices[i],
                                selected: i == settings.accentIndex,
                                onTap: () => settings.setAccentIndex(i),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Pure black'),
                          subtitle: const Text('True black surfaces in dark mode'),
                          value: settings.pureBlack,
                          onChanged: settings.setPureBlack,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              _SectionCard(
                title: 'Playback',
                children: [
                  ListTile(
                    leading: const Icon(Icons.equalizer_rounded),
                    title: const Text('Equalizer'),
                    subtitle: Text(
                      services.equalizer.isSupported
                          ? 'Presets and per-band sliders, using the system equalizer'
                          : 'Available in the Android app',
                    ),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => showEqualizerSheet(context),
                  ),
                  SwitchListTile(
                    title: const Text('Restore last session'),
                    subtitle: const Text('Bring back your queue and position on launch, paused'),
                    value: settings.persistSession,
                    onChanged: (value) async {
                      await settings.setPersistSession(value);
                      await services.playback.setPersistSession(value);
                    },
                  ),
                ],
              ),
              _SectionCard(
                title: 'Sources',
                children: [
                  ListTile(
                    leading: const Icon(Icons.dns_rounded),
                    title: const Text('Your music server'),
                    subtitle: Text(_subsonicSubtitle(settings.subsonic)),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () => _showSubsonicSheet(context, services),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Text(
                      'Built in: Radio Browser (live radio), the Apple Podcasts directory with RSS feeds '
                      '(podcasts), LRCLIB (lyrics) and audio files on this device. None of them need an account.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              _SectionCard(
                title: 'Updates',
                children: [
                  ListTile(
                    leading: const Icon(Icons.system_update_rounded),
                    title: Text(
                      updates.hasUpdate
                          ? 'Update available: v${updates.update!.versionName}'
                          : '${AppConfig.appName} ${updates.currentVersionName} (build ${updates.currentVersionCode})',
                    ),
                    subtitle: Text(_updateSubtitle(updates)),
                    trailing: updates.hasUpdate
                        ? FilledButton(
                            onPressed: () => showUpdateDialog(context, services),
                            child: const Text('Install'),
                          )
                        : TextButton(
                            onPressed: () => checkForUpdatesAndShow(context, services),
                            child: const Text('Check'),
                          ),
                  ),
                ],
              ),
              _SectionCard(
                title: 'Data & privacy',
                children: [
                  SwitchListTile(
                    secondary: const Icon(Icons.insights_rounded),
                    title: const Text('Anonymous usage analytics'),
                    subtitle: Text(
                      services.analytics.isAvailable
                          ? 'Share app usage and performance with Google Analytics'
                          : 'Google Analytics is not configured in this build',
                    ),
                    value: settings.analyticsEnabled,
                    onChanged: (value) async {
                      await settings.setAnalyticsEnabled(value);
                      await services.analytics.setEnabled(value);
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.history_rounded),
                    title: const Text('Clear listening history'),
                    subtitle: Text(
                      '${library.history.length} ${library.history.length == 1 ? 'entry' : 'entries'} on this device',
                    ),
                    onTap: () => _confirmClearHistory(context, services),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Text(
                      'Lyr has no accounts. Anonymous usage analytics are sent to Google Analytics to help '
                      'improve the app, and you can turn them off above. Your library, playlists, history, '
                      'settings and server details stay on this device. Searches and streams go straight from '
                      'your device to the sources listed above.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
              _SectionCard(
                title: 'About',
                children: [
                  ListTile(
                    leading: const Icon(Icons.music_note_rounded),
                    title: const Text(AppConfig.appName),
                    subtitle: const Text(AppConfig.tagline),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    child: Text(
                      'Lyr is not affiliated with Radio Browser, Apple, LRCLIB or any server you connect to. '
                      'All third-party names belong to their owners.',
                      style: theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.only(top: 14, bottom: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
                child: Text(
                  title.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.2,
                  ),
                ),
              ),
              ...children,
            ],
          ),
        ),
      ),
    );
  }
}

class _AccentDot extends StatelessWidget {
  const _AccentDot({required this.choice, required this.selected, required this.onTap});

  final AccentChoice choice;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: choice.name,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: choice.color,
            shape: BoxShape.circle,
            border: selected ? Border.all(color: scheme.onSurface, width: 3) : null,
            boxShadow: [
              BoxShadow(color: choice.color.withValues(alpha: 0.35), blurRadius: 10),
            ],
          ),
          child: selected ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
        ),
      ),
    );
  }
}

Future<void> _showSubsonicSheet(BuildContext context, AppServices services) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _SubsonicSheet(services: services),
  );
}

class _SubsonicSheet extends StatefulWidget {
  const _SubsonicSheet({required this.services});

  final AppServices services;

  @override
  State<_SubsonicSheet> createState() => _SubsonicSheetState();
}

class _SubsonicSheetState extends State<_SubsonicSheet> {
  late final TextEditingController _url;
  late final TextEditingController _username;
  late final TextEditingController _password;
  bool _testing = false;
  String? _message;
  bool _messageIsError = false;

  @override
  void initState() {
    super.initState();
    final config = widget.services.settings.subsonic;
    _url = TextEditingController(text: config?.serverUrl ?? '');
    _username = TextEditingController(text: config?.username ?? '');
    _password = TextEditingController(text: config?.password ?? '');
  }

  @override
  void dispose() {
    _url.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _saveAndTest() async {
    FocusScope.of(context).unfocus();
    final url = _url.text.trim();
    final username = _username.text.trim();
    final password = _password.text;
    if (url.isEmpty || username.isEmpty || password.isEmpty) {
      setState(() {
        _message = 'Fill in the server address, username and password.';
        _messageIsError = true;
      });
      return;
    }
    final config = SubsonicConfig(serverUrl: url, username: username, password: password);
    setState(() {
      _testing = true;
      _message = null;
    });
    try {
      await widget.services.subsonic.testConnection(config);
      await widget.services.settings.setSubsonic(config);
      unawaited(widget.services.catalog.refresh());
      if (!mounted) return;
      final navigator = Navigator.of(context);
      final messenger = ScaffoldMessenger.of(context);
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Connected to your music server')));
    } on SourceException catch (error) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _message = error.message;
        _messageIsError = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _testing = false;
        _message = 'Could not connect to that server.';
        _messageIsError = true;
      });
    }
  }

  Future<void> _disconnect() async {
    await widget.services.settings.setSubsonic(null);
    unawaited(widget.services.catalog.refresh());
    if (!mounted) return;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    navigator.pop();
    messenger.showSnackBar(const SnackBar(content: Text('Music server disconnected')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasExisting = widget.services.settings.subsonic?.isComplete ?? false;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Your music server',
              style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Connect any Subsonic-compatible server such as Navidrome, Gonic, Airsonic or Nextcloud Music. '
              'The address, username and password are saved only on this device.',
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _url,
              keyboardType: TextInputType.url,
              autocorrect: false,
              decoration: const InputDecoration(
                labelText: 'Server address',
                hintText: 'https://music.example.com',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _username,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Username'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _password,
              obscureText: true,
              autocorrect: false,
              decoration: const InputDecoration(labelText: 'Password'),
              onSubmitted: (_) => _testing ? null : _saveAndTest(),
            ),
            if (_message != null) ...[
              const SizedBox(height: 12),
              Text(
                _message!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: _messageIsError ? scheme.error : scheme.primary,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                if (hasExisting)
                  TextButton(
                    onPressed: _testing ? null : _disconnect,
                    child: const Text('Disconnect'),
                  ),
                const Spacer(),
                FilledButton(
                  onPressed: _testing ? null : _saveAndTest,
                  child: _testing
                      ? const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text('Testing…'),
                          ],
                        )
                      : Text(hasExisting ? 'Save & test' : 'Connect'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
