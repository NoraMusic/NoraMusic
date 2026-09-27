class PlaylistCategory {
  const PlaylistCategory({
    required this.id,
    required this.name,
    this.group = '',
    this.hot = false,
  });

  /// Opaque provider identifier. Kuwo includes its digest routing type.
  final String id;
  final String name;
  final String group;
  final bool hot;
}
