import 'dart:async';
import 'dart:math';

class SensorSample {
  final double s1;
  final double s2;
  final String raw;

  SensorSample(this.s1, this.s2, this.raw);
}

class GroundBluetoothService {
  final StreamController<String> _rawLogController =
      StreamController<String>.broadcast();
  bool simulationMode = true;
  bool _connected = false;
  final Random _rng = Random();

  Stream<String> get rawLogStream => _rawLogController.stream;
  bool get isConnected => _connected;

  Future<SensorSample> captureBurstAverage({
    int x = 0,
    int y = 0,
    int gridW = 8,
    int gridH = 8,
  }) async {
    await Future.delayed(const Duration(milliseconds: 220));
    final bool insideBox = x >= 2 && x <= 4 && y >= 2 && y <= 5;
    final double baseS1 = insideBox ? 42.0 : 100.0;
    final double baseS2 = insideBox ? 88.0 : 98.0;
    final double noise1 = (_rng.nextDouble() - 0.5) * 3.0;
    final double noise2 = (_rng.nextDouble() - 0.5) * 3.0;
    final s1 = baseS1 + noise1;
    final s2 = baseS2 + noise2;
    final raw = '${s1.toStringAsFixed(1)},${s2.toStringAsFixed(1)}';
    final prefix = (simulationMode || !_connected) ? '[محاكاة]' : '[جهاز]';
    _rawLogController.add('$prefix $raw');
    return SensorSample(s1, s2, raw);
  }

  void disconnect() {
    _connected = false;
  }
}
