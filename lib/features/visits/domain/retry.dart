/// Sample the upper 20% of each exponential window to spread retries.
Duration retryDelay(int attempt, {double sample = 1}) {
  final ceiling = 15000 << attempt.clamp(0, 3);
  return Duration(
    milliseconds: (ceiling * (0.8 + 0.2 * sample.clamp(0, 1))).round(),
  );
}
