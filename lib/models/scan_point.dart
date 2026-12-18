class ScanPoint {
  final int x;
  final int y;
  final double s1;
  final double s2;
  final double diff; // القيمة التفاضلية S1 - S2
  final DateTime timestamp;

  ScanPoint({
    required this.x,
    required this.y,
    required this.s1,
    required this.s2,
    required this.diff,
    required this.timestamp,
  });

  Map<String, dynamic> toJson() => {
        'x': x,
        'y': y,
        's1': s1,
        's2': s2,
        'diff': diff,
        'timestamp': timestamp.toIso8601String(),
      };
}
