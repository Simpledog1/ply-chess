/// Why a file can't be imported, in words for the player.
class ImportProblem implements Exception {
  const ImportProblem(this.message);
  final String message;

  @override
  String toString() => message;
}
