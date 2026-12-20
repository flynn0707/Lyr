import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/sources/content_source.dart';
import '../data/sources/source_registry.dart';

/// Loads the Home shelves from every available source. A failing source does
/// not block the others; its message is kept in [errors].
class CatalogController extends ChangeNotifier {
  CatalogController(this._sources);

  final SourceRegistry _sources;

  List<HomeSection> _sections = const [];
  final Map<String, String> _errors = {};
  bool _loading = false;
  bool _loadedOnce = false;

  List<HomeSection> get sections => _sections;
  Map<String, String> get errors => Map.unmodifiable(_errors);
  bool get isLoading => _loading;
  bool get hasLoaded => _loadedOnce;

  Future<void> loadIfNeeded() {
    if (_loadedOnce || _loading) return Future.value();
    return refresh();
  }

  Future<void> refresh() async {
    if (_loading) return;
    _loading = true;
    notifyListeners();

    final available = _sources.available;
    final results = await Future.wait(available.map(_loadSource));

    final sections = <HomeSection>[];
    final errors = <String, String>{};
    for (final result in results) {
      if (result.error != null) errors[result.sourceId] = result.error!;
      for (final section in result.sections) {
        if (!section.isEmpty) sections.add(section);
      }
    }

    _sections = sections;
    _errors
      ..clear()
      ..addAll(errors);
    _loading = false;
    _loadedOnce = true;
    notifyListeners();
  }

  Future<({String sourceId, List<HomeSection> sections, String? error})> _loadSource(
    ContentSource source,
  ) async {
    try {
      final sections = await source.homeSections().timeout(const Duration(seconds: 25));
      return (sourceId: source.id, sections: sections, error: null);
    } on SourceException catch (error) {
      return (sourceId: source.id, sections: const <HomeSection>[], error: error.message);
    } catch (_) {
      return (
        sourceId: source.id,
        sections: const <HomeSection>[],
        error: 'Could not load content from this source.',
      );
    }
  }
}
