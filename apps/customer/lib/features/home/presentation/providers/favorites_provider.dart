import 'package:data/data.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../../core/l10n/app_strings.dart';
import '../../../auth/presentation/providers/auth_controller.dart';
import 'home_controller.dart';

part 'favorites_provider.g.dart';

/// Normalizes a favorite vendor map returned by `GET /customers/me/favorites`
/// into the canonical map shape consumed by `VendorCard` and `VendorDetailScreen`.
///
/// When [cachedHomeVendor] is available (already loaded by `homeControllerProvider`),
/// non-empty fields from the backend favorites payload take precedence while
/// richer location-aware metadata (`distanceKm`, `deliveryTime`, `deliveryFeeAmount`,
/// `storeNameAr`, `status`, `rating`, `ratingCount`) are preserved without
/// fabricating any missing values.
Map<String, dynamic> normalizeFavoriteVendorMap(
  Map<String, dynamic> raw, {
  Map<String, dynamic>? cachedHomeVendor,
}) {
  final merged = <String, dynamic>{
    ...?cachedHomeVendor,
  };

  for (final entry in raw.entries) {
    final value = entry.value;
    if (value == null) continue;
    if (value is String && value.trim().isEmpty && merged[entry.key] != null) {
      continue;
    }
    merged[entry.key] = value;
  }

  final id = (merged['id'] ?? merged['vendorId'] ?? '').toString().trim();
  final storeName = (merged['storeName'] ?? merged['name'] ?? '').toString().trim();
  final storeNameAr =
      (merged['storeNameAr'] ?? merged['nameAr'] ?? '').toString().trim();

  merged['id'] = id;
  if (storeName.isNotEmpty) {
    merged['storeName'] = storeName;
    merged['name'] = storeName;
  }
  if (storeNameAr.isNotEmpty) {
    merged['storeNameAr'] = storeNameAr;
    merged['nameAr'] = storeNameAr;
  }

  final logo = merged['logo']?.toString().trim();
  final coverImage = merged['coverImage']?.toString().trim();
  if ((merged['image']?.toString().trim() ?? '').isEmpty) {
    if (coverImage != null && coverImage.isNotEmpty) {
      merged['image'] = coverImage;
    } else if (logo != null && logo.isNotEmpty) {
      merged['image'] = logo;
    }
  }

  if (merged['description'] != null && merged['vendor'] == null) {
    merged['vendor'] = merged['description'];
  }
  if (merged['descriptionAr'] != null && merged['vendorAr'] == null) {
    merged['vendorAr'] = merged['descriptionAr'];
  }

  final vertical = merged['vertical'];
  if (merged['type'] == null && vertical is Map && vertical['slug'] != null) {
    merged['type'] = vertical['slug'].toString();
  }

  return merged;
}

/// Extracts raw vendor maps from `GET /customers/me/favorites` responses.
List<Map<String, dynamic>> extractFavoriteVendorsPayload(dynamic data) {
  List<dynamic> rawList = const [];
  if (data is Map && data['vendors'] is List) {
    rawList = data['vendors'] as List<dynamic>;
  } else if (data is List) {
    rawList = data;
  }

  final result = <Map<String, dynamic>>[];
  for (final item in rawList) {
    if (item is! Map) continue;
    final map = Map<String, dynamic>.from(item);
    final nestedVendor = map['vendor'];
    if (nestedVendor is Map) {
      final vendorMap = Map<String, dynamic>.from(nestedVendor);
      if ((vendorMap['id']?.toString().trim() ?? '').isEmpty &&
          map['vendorId'] != null) {
        vendorMap['id'] = map['vendorId'].toString();
      }
      result.add(vendorMap);
    } else {
      result.add(map);
    }
  }
  return result;
}

/// Fetches the authenticated customer's favorited vendors from the backend
/// (`GET /customers/me/favorites`), enriching them with any already-loaded
/// home vendor metadata without triggering extra network requests.
final favoriteVendorsProvider =
    FutureProvider.autoDispose<List<Map<String, dynamic>>>((ref) async {
  final authStatus = ref.watch(authControllerProvider);
  if (authStatus != AuthStatus.authenticated) {
    return const [];
  }

  final repo = ref.read(customerFavoritesRepositoryProvider);
  final data = await repo.getFavorites();
  final rawVendors = extractFavoriteVendorsPayload(data);

  final Map<String, Map<String, dynamic>> homeById = {};
  bool enforceZoneFilter = false;
  if (ref.exists(homeControllerProvider)) {
    final homeState = ref.watch(homeControllerProvider);
    final homeVendors = homeState.value?.products;
    if (homeVendors != null) {
      enforceZoneFilter = true;
      for (final v in homeVendors) {
        final id = v['id']?.toString().trim() ?? '';
        if (id.isNotEmpty) {
          homeById[id] = v;
        }
      }
    }
  }

  final normalized = <Map<String, dynamic>>[];
  final seenIds = <String>{};
  final allFavoriteIds = <String>{};
  for (final raw in rawVendors) {
    final id = (raw['id'] ?? raw['vendorId'] ?? '').toString().trim();
    if (id.isEmpty || !allFavoriteIds.add(id)) continue;
    if (enforceZoneFilter && !homeById.containsKey(id)) {
      continue;
    }
    seenIds.add(id);
    normalized.add(
      normalizeFavoriteVendorMap(raw, cachedHomeVendor: homeById[id]),
    );
  }

  // Keep favoritesProvider ID set synchronized with the latest backend list.
  Future.microtask(() {
    if (ref.exists(favoritesProvider)) {
      ref.read(favoritesProvider.notifier).syncFromIds(allFavoriteIds);
    }
  });

  return normalized;
});

/// Displays a concise, theme-aware toast message when a vendor is added to or
/// removed from the customer's favorites list.
void showVendorFavoriteFeedback(
  BuildContext context, {
  required bool? isFavorite,
}) {
  if (!context.mounted) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;

  final s = AppStrings.of(context);
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final IconData icon;
  final Color iconColor;
  final String message;
  final Color backgroundColor;
  final Color textColor;

  if (isFavorite == null) {
    icon = Icons.error_outline_rounded;
    iconColor = Colors.white;
    message = s.favoriteUpdateFailed;
    backgroundColor = const Color(0xFFDC2626);
    textColor = Colors.white;
  } else if (isFavorite) {
    icon = Icons.favorite_rounded;
    iconColor = const Color(0xFFF87171);
    message = s.addedToFavorites;
    backgroundColor = isDark ? const Color(0xFF16203B) : const Color(0xFF181613);
    textColor = Colors.white;
  } else {
    icon = Icons.favorite_border_rounded;
    iconColor = const Color(0xFFE8B84B);
    message = s.removedFromFavorites;
    backgroundColor = isDark ? const Color(0xFF16203B) : const Color(0xFF181613);
    textColor = Colors.white;
  }

  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
        backgroundColor: backgroundColor,
        elevation: 6,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isFavorite == null
                ? Colors.transparent
                : const Color(0xFFE5A93C).withValues(alpha: 0.45),
            width: 1,
          ),
        ),
        content: Row(
          children: [
            Icon(icon, color: iconColor, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(
                  color: textColor,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
}

@riverpod
class Favorites extends _$Favorites {
  @override
  Set<String> build() {
    ref.listen<AuthStatus>(authControllerProvider, (prev, next) {
      if (next == AuthStatus.authenticated) {
        _fetchFavorites();
      } else if (next == AuthStatus.unauthenticated) {
        state = {};
      }
    });

    final authStatus = ref.read(authControllerProvider);
    if (authStatus == AuthStatus.authenticated) {
      _fetchFavorites();
    }
    return {};
  }

  /// Replaces the local set of favorite vendor IDs when a fresh list has
  /// already been loaded from `GET /customers/me/favorites`.
  void syncFromIds(Set<String> ids) {
    if (state.length == ids.length && state.containsAll(ids)) return;
    state = Set<String>.from(ids);
  }

  Future<void> refresh() => _fetchFavorites();

  Future<void> _fetchFavorites() async {
    final authStatus = ref.read(authControllerProvider);
    if (authStatus != AuthStatus.authenticated) {
      state = {};
      return;
    }

    try {
      final repo = ref.read(customerFavoritesRepositoryProvider);
      final data = await repo.getFavorites();

      final vendors = extractFavoriteVendorsPayload(data);
      state = vendors
          .map((e) => (e['vendorId'] ?? e['id'])?.toString().trim())
          .where((id) => id != null && id.isNotEmpty)
          .cast<String>()
          .toSet();
    } catch (e) {
      debugPrint('Error fetching favorites: $e');
    }
  }

  Future<bool?> toggleFavorite(String vendorId) async {
    final isFav = state.contains(vendorId);
    final nextIsFav = !isFav;

    // Optimistic update
    if (isFav) {
      state = {...state}..remove(vendorId);
    } else {
      state = {...state, vendorId};
    }

    try {
      final repo = ref.read(customerFavoritesRepositoryProvider);
      final response = await repo.toggleFavoriteVendor(vendorId);
      final serverIsFav = response is Map && response['isFavorite'] is bool
          ? response['isFavorite'] as bool
          : nextIsFav;
      if (serverIsFav) {
        state = {...state, vendorId};
      } else {
        state = {...state}..remove(vendorId);
      }
      if (ref.exists(favoriteVendorsProvider)) {
        ref.invalidate(favoriteVendorsProvider);
      }
      return serverIsFav;
    } catch (e) {
      debugPrint('Error toggling favorite: $e');
      // Revert on error
      if (isFav) {
        state = {...state, vendorId};
      } else {
        state = {...state}..remove(vendorId);
      }
      return null;
    }
  }
}
