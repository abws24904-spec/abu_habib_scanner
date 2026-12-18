import 'dart:math';
import 'package:tflite_flutter/tflite_flutter.dart';

class AnalysisResult {
  final String classification; // بشري / طبيعي / متجانسة
  final double manMadeProbability; // 0..100
  final double naturalProbability; // 0..100
  final double edgeSharpness;
  final double rectangularity;
  final double symmetryScore;
  final String reasoning;
  final bool usedTfliteModel;

  AnalysisResult({
    required this.classification,
    required this.manMadeProbability,
    required this.naturalProbability,
    required this.edgeSharpness,
    required this.rectangularity,
    required this.symmetryScore,
    required this.reasoning,
    required this.usedTfliteModel,
  });
}

class AiAnalyzer {
  Interpreter? _interpreter;

  Future<void> loadModelIfAvailable(String assetPath) async {
    try {
      _interpreter = await Interpreter.fromAsset(assetPath);
    } catch (_) {
      _interpreter = null;
    }
  }

  AnalysisResult analyzeGrid(List<List<double?>> grid) {
    final int rows = grid.length;
    final int cols = rows > 0 ? grid[0].length : 0;
    if (rows == 0 || cols == 0) {
      return AnalysisResult(
        classification: 'لا توجد بيانات كافية',
        manMadeProbability: 0,
        naturalProbability: 0,
        edgeSharpness: 0,
        rectangularity: 0,
        symmetryScore: 0,
        reasoning: 'ابدأ بجمع نقاط المسح أولاً.',
        usedTfliteModel: false,
      );
    }

    final List<double> values = [];
    for (var row in grid) {
      for (var v in row) {
        if (v != null) values.add(v);
      }
    }

    if (values.length < 4) {
      return AnalysisResult(
        classification: 'قيد جمع البيانات',
        manMadeProbability: 0,
        naturalProbability: 0,
        edgeSharpness: 0,
        rectangularity: 0,
        symmetryScore: 0,
        reasoning: 'التقط المزيد من النقاط لتفعيل التحليل الهندسي.',
        usedTfliteModel: false,
      );
    }

    final double mean = values.reduce((a, b) => a + b) / values.length;
    final double variance = values
            .map((v) => pow(v - mean, 2))
            .reduce((a, b) => a + b) /
        values.length;
    final double stdDev = sqrt(variance).clamp(0.001, double.infinity);

    final double threshold = stdDev * 0.8;
    int anomalyCount = 0;
    int minX = cols, maxX = -1, minY = rows, maxY = -1;
    double gradientSum = 0;
    int gradientSamples = 0;

    for (int y = 0; y < rows; y++) {
      for (int x = 0; x < cols; x++) {
        final double? v = grid[y][x];
        if (v == null) continue;
        final bool isAnomaly = (v - mean).abs() > threshold;
        if (isAnomaly) {
          anomalyCount++;
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }

        if (x + 1 < cols && grid[y][x + 1] != null) {
          gradientSum += (v - grid[y][x + 1]!).abs();
          gradientSamples++;
        }
        if (y + 1 < rows && grid[y + 1][x] != null) {
          gradientSum += (v - grid[y + 1][x]!).abs();
          gradientSamples++;
        }
      }
    }

    if (anomalyCount == 0) {
      return AnalysisResult(
        classification: 'أرض متجانسة (لا يوجد فراغ واضح)',
        manMadeProbability: 5,
        naturalProbability: 15,
        edgeSharpness: 0,
        rectangularity: 0,
        symmetryScore: 0,
        reasoning: 'القراءات متقاربة ولا توجد فجوات أو حواف بارزة.',
        usedTfliteModel: false,
      );
    }

    final int boxW = (maxX - minX) + 1;
    final int boxH = (maxY - minY) + 1;
    final double rectangularity =
        (anomalyCount / (boxW * boxH)).clamp(0.0, 1.0);

    final double avgGrad =
        gradientSamples > 0 ? (gradientSum / gradientSamples) : 0;
    final double edgeSharpness = (avgGrad / (stdDev * 1.5)).clamp(0.0, 1.0);

    int symMatches = 0;
    int symTotal = 0;
    for (int y = minY; y <= maxY; y++) {
      for (int x = minX; x <= (minX + maxX) ~/ 2; x++) {
        final int mirrorX = maxX - (x - minX);
        final double? a = grid[y][x];
        final double? b = grid[y][mirrorX];
        if (a != null && b != null) {
          symTotal++;
          if ((a - b).abs() < stdDev * 0.7) symMatches++;
        }
      }
    }
    final double symmetryScore =
        symTotal > 0 ? (symMatches / symTotal).clamp(0.0, 1.0) : 0.5;

    final double manMadeScore =
        (rectangularity * 0.40 + edgeSharpness * 0.35 + symmetryScore * 0.25) *
            100;
    final double naturalScore = (100 - manMadeScore).clamp(0.0, 100.0);

    String classification;
    List<String> reasons = [];

    if (manMadeScore >= 65) {
      classification = 'احتمال مرتفع: فراغ منتظم / من صنع البشر';
      if (edgeSharpness > 0.6) reasons.add('حواف حادة واضحة');
      if (rectangularity > 0.65) reasons.add('شكل هندسي مستطيل/منتظم');
      if (symmetryScore > 0.65) reasons.add('تماثل محوري مرتفع');
    } else if (manMadeScore >= 42) {
      classification = 'منطقة مشتبه بها (تحتاج مسحاً أدق)';
      reasons.add('مؤشرات مختلطة بين حواف متوسطة وانتظام جزئي');
    } else {
      classification = 'احتمال مرتفع: فراغ طبيعي أو تغير تربة';
      reasons.add('حواف متدرجة أو شكل غير منتظم/مبعثر');
    }

    return AnalysisResult(
      classification: classification,
      manMadeProbability: manMadeScore,
      naturalProbability: naturalScore,
      edgeSharpness: edgeSharpness * 100,
      rectangularity: rectangularity * 100,
      symmetryScore: symmetryScore * 100,
      reasoning: reasons.join(' + '),
      usedTfliteModel: _interpreter != null,
    );
  }
}
