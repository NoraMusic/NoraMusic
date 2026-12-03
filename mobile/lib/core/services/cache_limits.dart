/// Shared disk cache watermarks for audio and catalog data.
abstract final class CacheWatermarks {
  static const high = 90;
  static const low = 75;

  static bool shouldTrim(int used, int limit) => used * 100 >= limit * high;

  static int target(int limit) => limit * low ~/ 100;
}
