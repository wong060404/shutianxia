import '../../domain/services/catalog_client.dart';

/// Holds all registered legal public-domain [CatalogClient]s so additional
/// Chinese public-domain catalogs can be added cleanly without UI/Domain
/// refactoring.
class CatalogRegistry {
  CatalogRegistry(List<CatalogClient> clients)
    : _clients = List<CatalogClient>.unmodifiable(clients) {
    if (_clients.isEmpty) {
      throw ArgumentError(
        'CatalogRegistry requires at least one CatalogClient',
      );
    }
  }

  final List<CatalogClient> _clients;

  List<CatalogClient> get clients => _clients;

  CatalogClient get defaultClient => _clients.first;

  CatalogClient? byId(String catalogId) {
    for (final client in _clients) {
      if (client.catalogId == catalogId) {
        return client;
      }
    }
    return null;
  }

  void closeAll() {
    for (final client in _clients) {
      client.close();
    }
  }
}
