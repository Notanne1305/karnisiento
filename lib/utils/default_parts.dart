/// A default (catalog) part that ships with KarniSiento and has a bundled
/// picture in `assets/images/parts/`.
///
/// The mapping from part name to picture lives here and in one place only, so
/// every screen that shows default parts displays the same image.
class DefaultPart {
  const DefaultPart({
    required this.id,
    required this.name,
    required this.assetImagePath,
  });

  /// Catalog id fragment; the Firestore document id is `default_$id`.
  final String id;
  final String name;
  /// Bundled asset, for example `assets/images/parts/perna.jpg`.
  final String assetImagePath;
}

/// Central registry of the default parts and their bundled pictures.
class DefaultParts {
  DefaultParts._();

  static const List<DefaultPart> all = <DefaultPart>[
    DefaultPart(id: 'scut', name: 'Scut', assetImagePath: 'assets/images/parts/scut.jpg'),
    DefaultPart(id: 'perna', name: 'Perna', assetImagePath: 'assets/images/parts/perna.jpg'),
    DefaultPart(id: 'ribs', name: 'Ribs', assetImagePath: 'assets/images/parts/ribs.jpg'),
    DefaultPart(id: 'buto', name: 'Buto', assetImagePath: 'assets/images/parts/buto.jpg'),
    DefaultPart(id: 'maskara', name: 'Maskara', assetImagePath: 'assets/images/parts/maskara.jpg'),
    DefaultPart(id: 'paa_hita', name: 'Paa/Hita', assetImagePath: 'assets/images/parts/paa_hita.jpg'),
    DefaultPart(id: 'laman_loob', name: 'Laman Loob', assetImagePath: 'assets/images/parts/laman_loob.jpg'),
    DefaultPart(id: 'bituka', name: 'Bituka', assetImagePath: 'assets/images/parts/bituka.jpg'),
    DefaultPart(id: 'ulo', name: 'Ulo', assetImagePath: 'assets/images/parts/ulo.jpg'),
  ];

  /// Firestore document id of a default part, e.g. `default_perna`.
  static String docId(String id) => 'default_$id';

  /// The default part with [id], or `null` when there is none.
  static DefaultPart? byId(String id) {
    try {
      return all.firstWhere((part) => part.id == id);
    } on StateError {
      return null;
    }
  }

  /// The default part with [name] (case-insensitive), or `null` when there is
  /// none.
  static DefaultPart? byName(String name) {
    final normalizedName = _normalizeName(name);
    try {
      return all.firstWhere(
        (part) => _normalizeName(part.name) == normalizedName,
      );
    } on StateError {
      return null;
    }
  }

  /// `true` when [name] names a default part.
  static bool isDefaultName(String name) => byName(name) != null;

  /// Bundled asset path for [name], or `null` when [name] is not a default
  /// part.
  static String? assetImagePathForName(String name) => byName(name)?.assetImagePath;

  static String _normalizeName(String value) =>
      value.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
}
