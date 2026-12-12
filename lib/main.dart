import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

late List<CameraDescription> _cameras;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _cameras = await availableCameras();
  runApp(const ARSceneApp());
}

class ARSceneApp extends StatelessWidget {
  const ARSceneApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'AR Scene Assistant',
      theme: ThemeData.dark(useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}

// 1. شاشة البداية والتعليمات
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('AR Environment Analyzer')),
      body: Padding(
        padding: const EdgeInsets.all(24.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(Icons.view_in_ar, size: 80, color: Colors.tealAccent),
            const SizedBox(height: 20),
            const Text(
              'المساعد الذكي للواقع المعزز ووصف المشهد',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('تعليمات الاستخدام:', style: TextStyle(fontWeight: FontWeight.bold)),
                    SizedBox(height: 8),
                    Text('1. اضغط على "Start AR Session" لفتح الكاميرا.'),
                    Text('2. اسحب المجسم 3D لتحريكه، وقرّب/ابعِد إصبعين لتكبيره أو تدويره.'),
                    Text('3. اضغط "وصف المشهد الآن" أو فعّل الوضع التلقائي لتحليل البيئة.'),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 30),
            ElevatedButton.icon(
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const CameraARScreen()),
                );
              },
              icon: const Icon(Icons.camera_alt),
              label: const Padding(
                padding: EdgeInsets.symmetric(vertical: 14),
                child: Text('Start AR Session', style: TextStyle(fontSize: 18)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// 2. شاشة الكاميرا + المجسم 3D التفاعلي + وصف المشهد
class CameraARScreen extends StatefulWidget {
  const CameraARScreen({super.key});

  @override
  State<CameraARScreen> createState() => _CameraARScreenState();
}

class _CameraARScreenState extends State<CameraARScreen> {
  // ضع مفتاح Gemini API الخاص بك هنا
  static const String apiKey = 'AQ.Ab8RN6JZ7QgYgHHVV-2WvW0pvksMRYUbGfBmWJ6YhjEEHCaWPQ';

  CameraController? _controller;
  bool _isAnalyzing = false;
  bool _autoMode = false;
  bool _show3DObject = true;
  bool _isObjectSelected = true;
  Timer? _autoTimer;
  String _description = 'وجّه الكاميرا، حرّك المجسم 3D، أو اضغط "وصف المشهد الآن"...';

  // إحداثيات وتحويلات المجسم 3D
  Offset _position = const Offset(110, 180);
  double _scale = 1.0;
  double _baseScale = 1.0;
  double _rotX = -0.35;
  double _rotY = 0.55;
  double _baseRotX = -0.35;
  double _baseRotY = 0.55;
  Offset _startFocalPoint = Offset.zero;
  Offset _startPosition = Offset.zero;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    if (_cameras.isEmpty) {
      setState(() => _description = 'لم يتم العثور على كاميرا في الجهاز.');
      return;
    }
    _controller = CameraController(
      _cameras.first,
      ResolutionPreset.medium,
      enableAudio: false,
    );
    try {
      await _controller!.initialize();
      if (mounted) setState(() {});
    } catch (e) {
      setState(() => _description = 'خطأ في تشغيل الكاميرا: $e');
    }
  }

  Future<void> _analyzeCurrentFrame() async {
    if (_controller == null || !_controller!.value.isInitialized || _isAnalyzing) {
      return;
    }

    setState(() {
      _isAnalyzing = true;
      _description = 'جاري تحليل المشهد عبر الإنترنت...';
    });

    try {
      final XFile imageFile = await _controller!.takePicture();
      final bytes = await imageFile.readAsBytes();
      final base64Image = base64Encode(bytes);

      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/gemini-2.5-flash:generateContent?key=$apiKey',
      );

      final response = await http.post(
        url,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'contents': [
            {
              'parts': [
                {
                  'text': 'صف باختصار ووضوح باللغة العربية العناصر والأسطح الموجودة في هذا المشهد أمام الكاميرا في 3 جمل كحد أقصى.'
                },
                {
                  'inline_data': {
                    'mime_type': 'image/jpeg',
                    'data': base64Image,
                  }
                }
              ]
            }
          ]
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final text = data['candidates']?[0]?['content']?['parts']?[0]?['text'] ??
            'لم يتم استلام وصف واضح.';
        setState(() => _description = text.trim());
      } else {
        setState(() => _description = 'خطأ من الخادم (${response.statusCode}): تأكد من الـ API Key والإنترنت.');
      }
    } catch (e) {
      setState(() => _description = 'تعذر الاتصال بالإنترنت أو تحليل الصورة: $e');
    } finally {
      if (mounted) setState(() => _isAnalyzing = false);
    }
  }

  void _toggleAutoMode(bool value) {
    setState(() => _autoMode = value);
    _autoTimer?.cancel();
    if (_autoMode) {
      _analyzeCurrentFrame();
      _autoTimer = Timer.periodic(const Duration(seconds: 6), (_) {
        if (!_isAnalyzing) _analyzeCurrentFrame();
      });
    }
  }

  void _resetSession() {
    _autoTimer?.cancel();
    setState(() {
      _autoMode = false;
      _show3DObject = true;
      _isObjectSelected = true;
      _position = const Offset(110, 180);
      _scale = 1.0;
      _rotX = -0.35;
      _rotY = 0.55;
      _description = 'تمت إعادة ضبط المشهد والمجسم 3D.';
    });
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isReady = _controller != null && _controller!.value.isInitialized;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AR Live + 3D Object'),
        actions: [
          IconButton(
            tooltip: 'Toggle 3D Object',
            icon: Icon(_show3DObject ? Icons.view_in_ar : Icons.hide_source),
            onPressed: () => setState(() => _show3DObject = !_show3DObject),
          ),
          IconButton(
            tooltip: 'Reset Session',
            icon: const Icon(Icons.refresh),
            onPressed: _resetSession,
          ),
        ],
      ),
      body: Stack(
        children: [
          // 1. الكاميرا الحية
          Positioned.fill(
            child: isReady
                ? CameraPreview(_controller!)
                : const Center(child: CircularProgressIndicator()),
          ),

          // 2. المجسم ثلاثي الأبعاد التفاعلي (سحب + تكبير/تصغير + تدوير)
          if (_show3DObject)
            Positioned(
              left: _position.dx,
              top: _position.dy,
              child: GestureDetector(
                onTap: () => setState(() => _isObjectSelected = !_isObjectSelected),
                onScaleStart: (details) {
                  _isObjectSelected = true;
                  _startFocalPoint = details.focalPoint;
                  _startPosition = _position;
                  _baseScale = _scale;
                  _baseRotX = _rotX;
                  _baseRotY = _rotY;
                },
                onScaleUpdate: (details) {
                  setState(() {
                    // تحريك المجسم بإصبع واحد أو أكثر
                    _position = _startPosition + (details.focalPoint - _startFocalPoint);

                    // تكبير وتصغير بالقرص (Pinch)
                    _scale = (_baseScale * details.scale).clamp(0.5, 2.5);

                    // تدوير المجسم عند استخدام إصبعين
                    if (details.pointerCount >= 2) {
                      final delta = details.focalPoint - _startFocalPoint;
                      _rotY = _baseRotY + delta.dx * 0.015;
                      _rotX = (_baseRotX - delta.dy * 0.015).clamp(-1.4, 1.4);
                    }
                  });
                },
                child: Interactive3DCube(
                  size: 110 * _scale,
                  rotX: _rotX,
                  rotY: _rotY,
                  isSelected: _isObjectSelected,
                ),
              ),
            ),

          // 3. لوحة التحكم والوصف السفلية
          Positioned(
            left: 16,
            right: 16,
            bottom: 24,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.78),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.tealAccent.withOpacity(0.5)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _description,
                    style: const TextStyle(fontSize: 15, height: 1.4),
                    textAlign: TextAlign.right,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isAnalyzing ? null : _analyzeCurrentFrame,
                          icon: const Icon(Icons.auto_awesome),
                          label: const Text('وصف المشهد الآن'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'تدوير المجسم',
                        onPressed: !_show3DObject
                            ? null
                            : () => setState(() => _rotY += math.pi / 4),
                        icon: const Icon(Icons.rotate_right),
                      ),
                      const SizedBox(width: 8),
                      Column(
                        children: [
                          Switch(
                            value: _autoMode,
                            onChanged: _toggleAutoMode,
                          ),
                          const Text('تلقائي', style: TextStyle(fontSize: 11)),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ويدجت رسم مكعب 3D حقيقي بإسقاط منظوري (Perspective Projection)
class Interactive3DCube extends StatelessWidget {
  final double size;
  final double rotX;
  final double rotY;
  final bool isSelected;

  const Interactive3DCube({
    super.key,
    required this.size,
    required this.rotX,
    required this.rotY,
    required this.isSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size + 36,
      height: size + 36,
      alignment: Alignment.center,
      decoration: isSelected
          ? BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.tealAccent.withOpacity(0.5), width: 1.5),
            )
          : null,
      child: CustomPaint(
        size: Size(size, size),
        painter: _Cube3DPainter(rotX: rotX, rotY: rotY, isSelected: isSelected),
      ),
    );
  }
}

class _Cube3DPainter extends CustomPainter {
  final double rotX;
  final double rotY;
  final bool isSelected;

  _Cube3DPainter({
    required this.rotX,
    required this.rotY,
    required this.isSelected,
  });

  // 8 رؤوس للمكعب في الفضاء الثلاثي
  static const List<List<double>> _vertices = [
    [-1, -1, -1],
    [1, -1, -1],
    [1, 1, -1],
    [-1, 1, -1],
    [-1, -1, 1],
    [1, -1, 1],
    [1, 1, 1],
    [-1, 1, 1],
  ];

  // 6 أوجه مرتبة حسب عمق Z لرسم الأوجه الخلفية ثم الأمامية
  static const List<List<int>> _faces = [
    [0, 1, 2, 3], // خلفي
    [4, 5, 6, 7], // أمامي
    [0, 4, 7, 3], // أيسر
    [1, 5, 6, 2], // أيمن
    [0, 1, 5, 4], // علوي
    [3, 2, 6, 7], // سفلي
  ];

  static const List<Color> _faceColors = [
    Color(0xAA00695C),
    Color(0xCC00BFA5),
    Color(0xBB00897B),
    Color(0xBB26A69A),
    Color(0xCC64FFDA),
    Color(0xAA004D40),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final double half = size.width * 0.32;
    final double cx = size.width / 2;
    final double cy = size.height / 2;
    const double fov = 4.2;

    final List<Offset> projected = [];
    final List<double> transformedZ = [];

    for (final v in _vertices) {
      double x = v[0] * half;
      double y = v[1] * half;
      double z = v[2] * half;

      // دوران حول محور Y
      final double cosY = math.cos(rotY);
      final double sinY = math.sin(rotY);
      final double x1 = x * cosY + z * sinY;
      final double z1 = -x * sinY + z * cosY;

      // دوران حول محور X
      final double cosX = math.cos(rotX);
      final double sinX = math.sin(rotX);
      final double y2 = y * cosX - z1 * sinX;
      final double z2 = y * sinX + z1 * cosX;

      final double normalizedZ = z2 / half;
      final double factor = fov / (fov - normalizedZ);

      projected.add(Offset(cx + x1 * factor, cy + y2 * factor));
      transformedZ.add(normalizedZ);
    }

    // ترتيب الأوجه من الأبعد للأقرب
    final faceOrder = List<int>.generate(_faces.length, (i) => i);
    faceOrder.sort((a, b) {
      double avgZa = 0;
      double avgZb = 0;
      for (final idx in _faces[a]) avgZa += transformedZ[idx];
      for (final idx in _faces[b]) avgZb += transformedZ[idx];
      return avgZa.compareTo(avgZb);
    });

    final borderPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = isSelected ? 2.0 : 1.3
      ..color = isSelected ? Colors.white : Colors.white70;

    for (final faceIdx in faceOrder) {
      final quad = _faces[faceIdx];
      final path = Path()
        ..moveTo(projected[quad[0]].dx, projected[quad[0]].dy)
        ..lineTo(projected[quad[1]].dx, projected[quad[1]].dy)
        ..lineTo(projected[quad[2]].dx, projected[quad[2]].dy)
        ..lineTo(projected[quad[3]].dx, projected[quad[3]].dy)
        ..close();

      final fillPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = _faceColors[faceIdx];

      canvas.drawPath(path, fillPaint);
      canvas.drawPath(path, borderPaint);
    }
  }

  @override
  bool shouldRepaint(covariant _Cube3DPainter oldDelegate) {
    return oldDelegate.rotX != rotX ||
        oldDelegate.rotY != rotY ||
        oldDelegate.isSelected != isSelected;
  }
}
