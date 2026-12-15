/// Semantic version used for update comparisons.
///
/// Release tags in this repository look like `v1.0.1-123`, where the numeric
/// suffix is the CI run number. A numeric `-suffix` is therefore treated as
/// build metadata, not as a pre-release marker. Non-numeric suffixes
/// (`-beta`, `-rc.1`, ...) and malformed tags are rejected so they can never
/// trigger an update prompt.
class SemanticVersion implements Comparable<SemanticVersion> {
  const SemanticVersion(this.major, this.minor, this.patch, {this.build = 0});

  final int major;
  final int minor;
  final int patch;

  /// Optional build number (the `-123` in `v1.0.1-123`, or `+1`). Build
  /// numbers are ignored by normal comparison; GitHub releases can compare
  /// them explicitly when both values come from the same CI run sequence.
  final int build;

  static final _number = RegExp(r'^\d+$');

  /// Parses `1.2.3`, `v1.2.3`, `1.2`, `v1.2.3-45` and `1.2.3+45`.
  /// Returns `null` for pre-releases and invalid tags.
  static SemanticVersion? parse(String? raw) {
    if (raw == null) return null;
    var text = raw.trim();
    if (text.isEmpty) return null;
    if (text.startsWith('v') || text.startsWith('V')) {
      text = text.substring(1);
    }

    var build = 0;
    final plus = text.indexOf('+');
    if (plus >= 0) {
      final metadata = text.substring(plus + 1);
      text = text.substring(0, plus);
      if (metadata.isNotEmpty && _number.hasMatch(metadata)) {
        build = int.tryParse(metadata) ?? 0;
      }
    }

    final dash = text.indexOf('-');
    if (dash >= 0) {
      final suffix = text.substring(dash + 1);
      // Only a numeric CI build suffix is accepted. Anything else is a
      // pre-release (1.0.2-beta) and must be ignored.
      if (!_number.hasMatch(suffix)) return null;
      build = int.tryParse(suffix) ?? build;
      text = text.substring(0, dash);
    }

    final parts = text.split('.');
    if (parts.isEmpty || parts.length > 3) return null;
    final numbers = <int>[];
    for (final part in parts) {
      if (!_number.hasMatch(part)) return null;
      final number = int.tryParse(part);
      if (number == null) return null;
      numbers.add(number);
    }
    while (numbers.length < 3) {
      numbers.add(0);
    }
    return SemanticVersion(numbers[0], numbers[1], numbers[2], build: build);
  }

  bool isNewerThan(SemanticVersion other) {
    if (major != other.major) return major > other.major;
    if (minor != other.minor) return minor > other.minor;
    return patch > other.patch;
  }

  int compareGithubReleaseTo(SemanticVersion other) {
    final byVersion = compareTo(other);
    return byVersion == 0 ? build.compareTo(other.build) : byVersion;
  }

  @override
  int compareTo(SemanticVersion other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  @override
  bool operator ==(Object other) =>
      other is SemanticVersion &&
      other.major == major &&
      other.minor == minor &&
      other.patch == patch;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}
