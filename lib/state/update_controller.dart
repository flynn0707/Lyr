import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../data/analytics/analytics_service.dart';
import '../data/update/update_installer.dart';
import '../data/update/update_service.dart';
import '../models/update_info.dart';
import 'settings_controller.dart';

enum UpdateStatus { idle, checking, upToDate, available, downloading, readyToInstall, error, unsupported }

/// Drives the in-app update flow: check the signed manifest, download the
/// matching APK, verify its SHA-256, then hand it to the Android installer.
class UpdateController extends ChangeNotifier {
  UpdateController({
    required UpdateService service,
    required UpdateInstaller installer,
    required SettingsController settings,
    required this.currentVersionCode,
    required this.currentVersionName,
    required this.updatesConfigured,
    AnalyticsService? analytics,
  })  : _service = service,
        _installer = installer,
        _settings = settings,
        _analytics = analytics;

  final UpdateService _service;
  final UpdateInstaller _installer;
  final SettingsController _settings;
  final AnalyticsService? _analytics;
  final int currentVersionCode;
  final String currentVersionName;
  final bool updatesConfigured;

  UpdateStatus _status = UpdateStatus.idle;
  UpdateInfo? _update;
  String? _errorMessage;
  double _progress = 0;
  bool _busy = false;

  UpdateStatus get status => _status;
  UpdateInfo? get update => _update;
  String? get errorMessage => _errorMessage;
  double get progress => _progress;
  bool get isBusy => _busy;

  /// Whether this build can install updates itself (Android + configured
  /// update channel).
  bool get canCheck => _installer.isSupported && updatesConfigured;

  /// A newer version is known to be available.
  bool get hasUpdate => _update != null && _update!.versionCode > currentVersionCode;

  /// A newer version is available and the user has not skipped it.
  bool get hasUnskippedUpdate => hasUpdate && _update!.versionCode != _settings.skippedUpdateVersion;

  Future<void> checkForUpdates({bool force = false}) async {
    if (_busy || _status == UpdateStatus.checking) return;
    if (!_installer.isSupported) {
      _status = UpdateStatus.unsupported;
      _errorMessage = 'Updates are delivered automatically on the web.';
      notifyListeners();
      return;
    }
    if (!updatesConfigured) {
      _status = UpdateStatus.unsupported;
      _errorMessage = 'This build has no update channel configured.';
      notifyListeners();
      return;
    }
    if (!force) {
      final last = _settings.lastUpdateCheck;
      if (last != null && DateTime.now().difference(last) < AppConfig.updateCheckInterval) {
        // Checked recently; keep whatever state we already have.
        if (_update == null) _status = UpdateStatus.idle;
        return;
      }
      if (_status == UpdateStatus.downloading) return;
    }

    _status = UpdateStatus.checking;
    _errorMessage = null;
    notifyListeners();
    try {
      final latest = await _service.fetchLatest();
      await _settings.markUpdateChecked(DateTime.now());
      if (latest.versionCode > currentVersionCode) {
        _update = latest;
        _status = UpdateStatus.available;
        _analytics?.logEvent('update_available', {
          'from_code': currentVersionCode,
          'to_code': latest.versionCode,
        });
      } else {
        _update = null;
        _status = UpdateStatus.upToDate;
      }
    } on UpdateException catch (error) {
      _errorMessage = error.message;
      _status = UpdateStatus.error;
    } catch (_) {
      _errorMessage = 'Could not check for updates right now.';
      _status = UpdateStatus.error;
    }
    notifyListeners();
  }

  Future<void> skipAvailableUpdate() async {
    final update = _update;
    if (update == null) return;
    await _settings.skipUpdateVersion(update.versionCode);
    notifyListeners();
  }

  Future<void> downloadAndInstall() async {
    final update = _update;
    if (update == null || _busy) return;
    _busy = true;
    _progress = 0;
    _errorMessage = null;
    _status = UpdateStatus.downloading;
    notifyListeners();
    try {
      final abis = await _installer.deviceAbis();
      final asset = update.pickAssetFor(abis);
      if (asset == null) {
        throw const UpdateException('This release has no build for your device.');
      }
      final path = await _installer.downloadApk(
        asset,
        versionName: update.versionName,
        onProgress: (progress) {
          _progress = progress;
          notifyListeners();
        },
      );
      _status = UpdateStatus.readyToInstall;
      notifyListeners();
      _analytics?.logEvent('update_downloaded', {'version_code': update.versionCode});
      await _installer.installApk(path);
    } on InstallPermissionException {
      _status = UpdateStatus.available;
      _errorMessage = 'Allow "Install unknown apps" for Lyr, then tap Install again.';
      notifyListeners();
      await _installer.openInstallPermissionSettings();
    } on UpdateException catch (error) {
      _status = UpdateStatus.error;
      _errorMessage = error.message;
      _analytics?.logEvent('update_failed', {'reason': 'update_error'});
    } catch (_) {
      _status = UpdateStatus.error;
      _errorMessage = 'The update could not be installed.';
      _analytics?.logEvent('update_failed', {'reason': 'install_error'});
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _service.dispose();
    _installer.dispose();
    super.dispose();
  }
}
