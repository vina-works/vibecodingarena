import 'package:vca_shared/vca_shared.dart';

import '../entities/managed_activity.dart';
import '../repositories/activity_management_repository.dart';

typedef ListCatalogActivities = Future<Result<List<ManagedActivity>>> Function({
  String? search,
  String? theme,
});

ListCatalogActivities makeListCatalogActivities({
  required ActivityManagementRepository repository,
}) {
  return ({String? search, String? theme}) {
    final cleanSearch = search?.trim();
    final cleanTheme = theme?.trim();
    return repository.listCatalog(
      search: (cleanSearch == null || cleanSearch.isEmpty) ? null : cleanSearch,
      theme: (cleanTheme == null || cleanTheme.isEmpty) ? null : cleanTheme,
    );
  };
}
