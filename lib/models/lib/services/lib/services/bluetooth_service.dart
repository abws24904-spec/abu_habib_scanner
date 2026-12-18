import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:flutter_bluetooth_serial/flutter_bluetooth_serial.dart';

class SensorSample {
  final double s1;
  final double s2;
  final String raw;

  SensorSample(this.s1, this.s2, this.raw);
}

class GroundBluetoothService {
  BluetoothConnection? _connection;
  final StreamController<String> _rawLogController =
      StreamController<String>.broadcast();
  final List<SensorSample> _recentSamples = [];
  String _buffer = '';
  bool simulationMode = true;
  final Random _rng = Random();

  Stream<String> get rawLogStream => _rawLogController.stream;
  bool get isConnected => _connection?.isConnected ?? false;

  Future<List<BluetoothDevice>> getPairedDevices() async {
    return await FlutterBluetoothSerial.instance.getBondedDevices();
  }

  Future<bool> connectClassic(String address) async {
    try {
      _connection = await BluetoothConnection.toAddress(address);
      simulationMode = false;
      _connection!.input?.listen(_onDataReceived, onDone: () {
        _connection = null;
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  void _onDataReceived(Uint8List data) {
    final chunk = utf8.decode(data, allowMalformed: true);
    _buffer += chunk;
    while (_buffer.contains('\n')) {
      final idx = _buffer.indexOf('\n');
      final line = _buffer.substring(0, idx).trim();
      _buffer = _buffer.substring(idx + 1);
      if (line.isNotEmpty) {
        _rawLogController.add(line);
        _parseLine(line);
      }
    }
  }

  void _parseLine(String line) {
    final matches = RegExp(r'-?\d+(\.\d+)?').allMatches(line).toList();
    if (matches.length >= 2) {
      final s1 = double.tryParse(matches[0].group(0) ?? '') ?? 0;
      final s2 = double.tryParse(matches[1].group(0) ?? '') ?? 0;
      _recentSamples.add(SensorSample(s1, s2, line));
      if (_recentSamples.length > 50) _recentSamples.removeAt(0);
    }
  }

  Future<SensorSample> captureBurstAverage({
    int x = 0,
    int y = 0,
    int gridW = 8,
    int gridH = 8,
  }) async {
    if (simulationMode || !isConnected) {
      await Future.delayed(const Duration(milliseconds: 220));
      final bool insideBox = x >= 2 && x <= 4 && y >= 2 && y <= 5;
      final double baseS1 = insideBox ? 42.0 : 100.0;
      final double baseS2 = insideBox ? 88.0 : 98.0;
      final double noise1 = (_rng.nextDouble() - 0.5) * 3.0;
      final double noise2 = (_rng.nextDouble() - 0.5) * 3.0;
      final s1 = baseS1 + noise1;
      final s2 = baseS2 + noise2;
      final raw = '${s1.toStringAsFixed(1)},${s2.toStringAsFixed(1)}';
      _rawLogController.add('[محاكاة] $raw');
      return SensorSample(s1, s2, raw);
    }

    _recentSamples.clear();
    await Future.delayed(const Duration(milliseconds: 600));
    if (_recentSamples.isEmpty) {
      return SensorSample(0, 0, 'لا توجد قراءات');
    }

    final double avgS1 = _recentSamples.map((e) => e.s1).reduce((a, b) => a + b) /
        _recentSamples.length;
    final double avgS2 = _recentSamples.map((e) => e.s2).reduce((a, b) => a + b) /
        _recentSamples.length;
    return SensorSample(
      avgS1,
      avgS2,
      'متوسط ${_recentSamples.length} قراءة',
    );
  }

  void disconnect() {
    _connection?.dispose();
    _connection = null;
  }
}
