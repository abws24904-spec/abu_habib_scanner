import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'services/ai_analyzer.dart';
import 'services/bluetooth_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const AbuHabibScannerApp());
}

class AbuHabibScannerApp extends StatelessWidget {
  const AbuHabibScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'أبو حبيب - محلل طبقات الأرض',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0D1117),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFFF59E0B),
          secondary: Color(0xFF22D3EE),
          surface: Color(0xFF161B22),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF161B22),
          elevation: 0,
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GroundBluetoothService _bt = GroundBluetoothService();
  final AiAnalyzer _analyzer = AiAnalyzer();

  int _selectedIndex = 0;
  int _gridW = 8;
  int _gridH = 8;
  int _curX = 0;
  int _curY = 0;
  bool _zigzag = true;
  bool _isCapturing = false;
  late List<List<double?>> _grid;
  final List<String> _logs = [];
  AnalysisResult? _lastResult;

  @override
  void initState() {
    super.initState();
    _resetGrid();
    _bt.rawLogStream.listen((line) {
      if (!mounted) return;
      setState(() {
        _logs.insert(0, line);
        if (_logs.length > 40) _logs.removeLast();
      });
    });
  }

  void _resetGrid() {
    _grid = List.generate(_gridH, (_) => List.filled(_gridW, null));
    _curX = 0;
    _curY = 0;
    _lastResult = _analyzer.analyzeGrid(_grid);
  }

  Future<void> _captureNextPoint() async {
    if (_isCapturing || _curY >= _gridH) return;
    setState(() => _isCapturing = true);
    HapticFeedback.mediumImpact();

    final sample = await _bt.captureBurstAverage(
      x: _curX,
      y: _curY,
      gridW: _gridW,
      gridH: _gridH,
    );
    final double diff = sample.s1 - sample.s2;

    setState(() {
      _grid[_curY][_curX] = diff;
      _advanceCursor();
      _lastResult = _analyzer.analyzeGrid(_grid);
      _isCapturing = false;
    });
  }

  void _advanceCursor() {
    if (_zigzag && _curY.isOdd) {
      if (_curX > 0) {
        _curX--;
      } else {
        _curY++;
      }
    } else {
      if (_curX < _gridW - 1) {
        _curX++;
      } else {
        _curY++;
        if (_zigzag && _curY < _gridH) {
          _curX = _gridW - 1;
        } else {
          _curX = 0;
        }
      }
    }
  }

  Color _heatColor(double? value, double minV, double maxV) {
    if (value == null) return const Color(0xFF1F2937);
    final double range = (maxV - minV).clamp(1.0, double.infinity);
    final double t = ((value - minV) / range).clamp(0.0, 1.0);
    if (t < 0.33) {
      return Color.lerp(const Color(0xFF0EA5E9), const Color(0xFF10B981), t / 0.33)!;
    } else if (t < 0.66) {
      return Color.lerp(const Color(0xFF10B981), const Color(0xFFF59E0B), (t - 0.33) / 0.33)!;
    } else {
      return Color.lerp(const Color(0xFFF59E0B), const Color(0xFFEF4444), (t - 0.66) / 0.34)!;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      _buildScanTab(),
      _buildHeatmapAndAiTab(),
      _buildSnifferTab(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'أبو حبيب',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 20,
                color: Color(0xFFF59E0B),
              ),
            ),
            Text(
              'محلل طبقات الأرض والفراغات بالذكاء الاصطناعي',
              style: TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Chip(
              backgroundColor: _bt.simulationMode
                  ? Colors.amber.withOpacity(0.2)
                  : Colors.green.withOpacity(0.2),
              label: Text(
                _bt.simulationMode ? 'وضع المحاكاة' : 'متصل',
                style: TextStyle(
                  fontSize: 11,
                  color: _bt.simulationMode ? Colors.amber : Colors.greenAccent,
                ),
              ),
            ),
          ),
        ],
      ),
      body: pages[_selectedIndex],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _selectedIndex,
        onDestinationSelected: (i) => setState(() => _selectedIndex = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.radar),
            label: 'المسح الميداني',
          ),
          NavigationDestination(
            icon: Icon(Icons.grid_on),
            label: 'الخريطة والتحليل',
          ),
          NavigationDestination(
            icon: Icon(Icons.bluetooth_searching),
            label: 'البلوتوث الخام',
          ),
        ],
      ),
    );
  }

  Widget _buildScanTab() {
    final bool finished = _curY >= _gridH;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('الموقع الحالي: (${_curX + 1} , ${_curY < _gridH ? _curY + 1 : _gridH})'),
                  Row(
                    children: [
                      const Text('متعرج'),
                      Switch(
                        value: _zigzag,
                        onChanged: (v) => setState(() => _zigzag = v),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(child: _buildGridView()),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 62,
            child: ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF59E0B),
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: finished || _isCapturing ? null : _captureNextPoint,
              icon: _isCapturing
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                    )
                  : const Icon(Icons.touch_app, size: 28),
              label: Text(
                finished ? 'اكتمل مسح الشبكة!' : 'التقاط نقطة المسح الآن',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => setState(_resetGrid),
            icon: const Icon(Icons.refresh),
            label: const Text('مسح جديد وإعادة تصفير الشبكة'),
          ),
        ],
      ),
    );
  }

  Widget _buildGridView() {
    final vals = _grid.expand((r) => r).whereType<double>().toList();
    final double minV = vals.isEmpty ? -50 : vals.reduce((a, b) => a < b ? a : b);
    final double maxV = vals.isEmpty ? 50 : vals.reduce((a, b) => a > b ? a : b);

    return GridView.builder(
      itemCount: _gridW * _gridH,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: _gridW,
        crossAxisSpacing: 4,
        mainAxisSpacing: 4,
      ),
      itemBuilder: (context, index) {
        final x = index % _gridW;
        final y = index ~/ _gridW;
        final val = _grid[y][x];
        final isCurrent = x == _curX && y == _curY;
        return Container(
          decoration: BoxDecoration(
            color: _heatColor(val, minV, maxV),
            borderRadius: BorderRadius.circular(6),
            border: isCurrent ? Border.all(color: Colors.white, width: 2.5) : null,
          ),
          child: Center(
            child: Text(
              val == null ? '${x + 1},${y + 1}' : val.toStringAsFixed(0),
              style: TextStyle(
                fontSize: 10,
                color: val == null ? Colors.white38 : Colors.black,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildHeatmapAndAiTab() {
    final res = _lastResult;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          color: const Color(0xFF161B22),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'تقرير الذكاء الاصطناعي والتحليل الهندسي',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFFF59E0B),
                  ),
                ),
                const Divider(),
                Text(
                  res?.classification ?? '—',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  res?.reasoning ?? '',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                _metricBar('احتمال فراغ من صنع البشر', res?.manMadeProbability ?? 0, const Color(0xFFF59E0B)),
                _metricBar('احتمال فراغ طبيعي / تربة', res?.naturalProbability ?? 0, const Color(0xFF22D3EE)),
                _metricBar('حدة الحواف (Gradient)', res?.edgeSharpness ?? 0, Colors.greenAccent),
                _metricBar('انتظام الشكل (Rectangularity)', res?.rectangularity ?? 0, Colors.purpleAccent),
                _metricBar('التماثل المحوري (Symmetry)', res?.symmetryScore ?? 0, Colors.orangeAccent),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        const Center(
          child: Text(
            'تطبيق أبو حبيب - الإصدار 1.0',
            style: TextStyle(color: Colors.white38, fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _metricBar(String label, double percent, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: const TextStyle(fontSize: 13)),
              Text('${percent.toStringAsFixed(0)}%', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: (percent / 100).clamp(0.0, 1.0),
            color: color,
            backgroundColor: Colors.white12,
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }

  Widget _buildSnifferTab() {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'مراقب بيانات البلوتوث الخام (Sniffer)',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            title: const Text('تفعيل وضع المحاكاة'),
            subtitle: const Text('أوقفه عند ربط الجهاز الحقيقي عبر البلوتوث'),
            value: _bt.simulationMode,
            onChanged: (v) => setState(() => _bt.simulationMode = v),
          ),
          const Divider(),
          Expanded(
            child: ListView.builder(
              itemCount: _logs.length,
              itemBuilder: (context, i) => Text(
                _logs[i],
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12, color: Colors.greenAccent),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
