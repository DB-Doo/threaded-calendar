final class DependencyLink {
  const DependencyLink({
    required this.id,
    required this.sourceCardId,
    required this.targetCardId,
  });

  final String id;
  final String sourceCardId;
  final String targetCardId;
}
