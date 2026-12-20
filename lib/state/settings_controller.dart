import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme/app_theme.dart';
import '../models/subsonic_config.dart';

/// User preferences persisted with SharedPreferences.
class SettingsController extends ChangeNotifier {
  SettingsController(this._prefs) {
    _read();
  }

  final SharedPreferences _prefs;

  static const _kThemeMode = 'theme_mode';
  static const _kAccent = 'accent_index';
  static const _kPureBlack = 'pure_black';
  static const _kSubsonic = 'subsonic_config';
  static const _kRecentSearches = 'recent_searches';
  static const _kLastUpdateCheck = 'last_update_check';
  static const _kPersistSession = 'persist_session';
  static const _kSkippedUpdate = 'skipped_update_version';
  static const _kAnalyticsEnabled = 'analytics_enabled';

  ThemeMode _themeMode = ThemeMode.system;
  int _accentIndex = 0;
  bool _pureBlack = false;
  SubsonicConfig? _subsonic;
  List<String> _recentSearches = [];
  DateTime? _lastUpdateCheck;
  bool _persistSession = true;
  int _skippedUpdateVersion = 0;
  bool _analyticsEnabled = true;

  ThemeMode get themeMode => _themeMode;
  int get accentIndex => _accentIndex;
  Color get accentColor => accentChoices[_accentIndex.clamp(0, accentChoices.length - 1)].color;
  bool get pureBlack => _pureBlack;
  SubsonicConfig? get subsonic => _subsonic;
  List<String> get recentSearches => List.unmodifiable(_recentSearches);
  DateTime? get lastUpdateCheck => _lastUpdateCheck;
  bool get persistSession => _persistSession;
  int get skippedUpdateVersion => _skippedUpdateVersion;

  /// Anonymous Google Analytics collection. On by default; the user can turn
  /// it off in Settings → Data & privacy.
  bool get analyticsEnabled => _analyticsEnabled;

  void _read() {
    final savedTheme = _prefs.getString(_kThemeMode);
    _themeMode = ThemeMode.values.firstWhere(
      (mode) => mode.name == savedTheme,
      orElse: () => ThemeMode.system,
    );
    _accentIndex = (_prefs.getInt(_kAccent) ?? 0).clamp(0, accentChoices.length - 1);
    _pureBlack = _prefs.getBool(_kPureBlack) ?? false;
    _persistSession = _prefs.getBool(_kPersistSession) ?? true;
    _skippedUpdateVersion = _prefs.getInt(_kSkippedUpdate) ?? 0;
    _analyticsEnabled = _prefs.getBool(_kAnalyticsEnabled) ?? true;
    final lastCheck = _prefs.getString(_kLastUpdateCheck);
    _lastUpdateCheck = lastCheck == null ? null : DateTime.tryParse(lastCheck);
    final rawSearches = _prefs.getStringList(_kRecentSearches);
    _recentSearches = rawSearches ?? [];
    final rawSubsonic = _prefs.getString(_kSubsonic);
    if (rawSubsonic != null) {
      try {
        final decoded = jsonDecode(rawSubsonic);
        if (decoded is Map) {
          _subsonic = SubsonicConfig.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {
        _subsonic = null;
      }
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    await _prefs.setString(_kThemeMode, mode.name);
    notifyListeners();
  }

  Future<void> setAccentIndex(int index) async {
    final clamped = index.clamp(0, accentChoices.length - 1);
    if (_accentIndex == clamped) return;
    _accentIndex = clamped;
    await _prefs.setInt(_kAccent, clamped);
    notifyListeners();
  }

  Future<void> setPureBlack(bool value) async {
    if (_pureBlack == value) return;
    _pureBlack = value;
    await _prefs.setBool(_kPureBlack, value);
    notifyListeners();
  }

  Future<void> setPersistSession(bool value) async {
    if (_persistSession == value) return;
    _persistSession = value;
    await _prefs.setBool(_kPersistSession, value);
    notifyListeners();
  }

  Future<void> setAnalyticsEnabled(bool value) async {
    if (_analyticsEnabled == value) return;
    _analyticsEnabled = value;
    await _prefs.setBool(_kAnalyticsEnabled, value);
    notifyListeners();
  }

  /// Pass null to disconnect the server and forget its details.
  Future<void> setSubsonic(SubsonicConfig? config) async {
    _subsonic = config;
    if (config == null) {
      await _prefs.remove(_kSubsonic);
    } else {
      await _prefs.setString(_kSubsonic, jsonEncode(config.toJson()));
    }
    notifyListeners();
  }

  Future<void> addRecentSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    _recentSearches.removeWhere((item) => item.toLowerCase() == trimmed.toLowerCase());
    _recentSearches.insert(0, trimmed);
    if (_recentSearches.length > 8) _recentSearches = _recentSearches.sublist(0, 8);
    await _prefs.setStringList(_kRecentSearches, _recentSearches);
    notifyListeners();
  }

  Future<void> clearRecentSearches() async {
    if (_recentSearches.isEmpty) return;
    _recentSearches = [];
    await _prefs.remove(_kRecentSearches);
    notifyListeners();
  }

  Future<void> markUpdateChecked(DateTime at) async {
    _lastUpdateCheck = at;
    await _prefs.setString(_kLastUpdateCheck, at.toIso8601String());
  }

  Future<void> skipUpdateVersion(int versionCode) async {
    _skippedUpdateVersion = versionCode;
    await _prefs.setInt(_kSkippedUpdate, versionCode);
    notifyListeners();
  }
}
