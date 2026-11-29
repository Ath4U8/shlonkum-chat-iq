import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:vibration/vibration.dart';

// عناوين الخادم بالترتيب: الوسيط (Cloudflare Worker) اولا ثم Supabase مباشرة
const List<String> kApiBaseUrls = [
  'https://iq-api.a00072288.workers.dev',
  'https://tfcpkoozqttdzligfizu.supabase.co',
];
// جداول هذا التطبيق منفصلة عن جداول التطبيقات الاخرى بنفس مشروع Supabase
const String kTablePrefix = 'iq_';
const String kApiAnonKey = 'sb_publishable_nbqpxqvicOkjDlrtQmbrug_J0r557Sv';

const Color kRoyal = Color(0xFF1B3A8F);
const Color kTurquoise = Color(0xFF00C2A8);
const Color kGold = Color(0xFFD9A441);
const Color kBeige = Color(0xFFFBF7EE);

const Color kNight = Color(0xFF0A1B52);
const Color kGoldLight = Color(0xFFF3D98B);
const Color kGoldDeep = Color(0xFFB9852C);

const LinearGradient kHeaderGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [kNight, kRoyal, Color(0xFF2450B8)],
);
const LinearGradient kGoldGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [kGoldLight, kGold, kGoldDeep],
);
const LinearGradient kMineGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xFF00C2A8), Color(0xFF008F8C)],
);

// نمط هندسي عباسي: نجوم ثمانية مرسومة بالكود
class GeoPatternPainter extends CustomPainter {
  final Color color;
  final double cell;
  GeoPatternPainter({required this.color, this.cell = 46});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;
    for (double y = 0; y < size.height + cell; y += cell) {
      for (double x = 0; x < size.width + cell; x += cell) {
        _star(canvas, p, Offset(x, y), cell * 0.42);
      }
    }
  }

  void _star(Canvas canvas, Paint p, Offset c, double r) {
    for (final rot in [0.0, pi / 4]) {
      final path = Path();
      for (int i = 0; i < 4; i++) {
        final a = rot + i * pi / 2 + pi / 4;
        final pt = Offset(c.dx + r * cos(a), c.dy + r * sin(a));
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      path.close();
      canvas.drawPath(path, p);
    }
    canvas.drawCircle(c, r * 0.28, p);
  }

  @override
  bool shouldRepaint(covariant GeoPatternPainter old) =>
      old.color != color || old.cell != cell;
}

class GeoPattern extends StatelessWidget {
  final Color color;
  final double cell;
  const GeoPattern({
    super.key,
    this.color = const Color(0x1AFFFFFF),
    this.cell = 46,
  });

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: CustomPaint(painter: GeoPatternPainter(color: color, cell: cell)),
      ),
    );
  }
}

// قوس عراقي مدبب
class ArchClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size s) {
    final w = s.width;
    final h = s.height;
    final p = Path();
    p.moveTo(0, h);
    p.lineTo(0, h * 0.5);
    p.cubicTo(0, h * 0.25, w * 0.38, h * 0.12, w * 0.5, 0);
    p.cubicTo(w * 0.62, h * 0.12, w, h * 0.25, w, h * 0.5);
    p.lineTo(w, h);
    p.close();
    return p;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class ArchFrame extends StatelessWidget {
  final double width;
  final double height;
  final Widget child;
  const ArchFrame({
    super.key,
    required this.width,
    required this.height,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        children: [
          Positioned.fill(
            child: ClipPath(
              clipper: ArchClipper(),
              child: Container(
                decoration: const BoxDecoration(gradient: kGoldGradient),
              ),
            ),
          ),
          Positioned.fill(
            child: Padding(
              padding: const EdgeInsets.all(3.5),
              child: ClipPath(
                clipper: ArchClipper(),
                child: Container(color: Colors.white, child: child),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OrnamentDivider extends StatelessWidget {
  const OrnamentDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 1.2,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0x00D9A441), kGold],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Transform.rotate(
            angle: pi / 4,
            child: Container(width: 8, height: 8, color: kGold),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 1.2,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [kGold, Color(0x00D9A441)],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// بطاقة بإطار ذهبي رفيع وظل ناعم
class GoldCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final EdgeInsets margin;
  const GoldCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.margin = EdgeInsets.zero,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(1.6),
      decoration: BoxDecoration(
        gradient: kGoldGradient,
        borderRadius: BorderRadius.circular(18),
        boxShadow: const [
          BoxShadow(
            color: Color(0x261B3A8F),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16.5),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  const GradientButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onPressed == null ? 0.75 : 1,
      child: Container(
        width: double.infinity,
        height: 54,
        decoration: BoxDecoration(
          gradient: kHeaderGradient,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: kGold, width: 1.6),
          boxShadow: const [
            BoxShadow(
              color: Color(0x401B3A8F),
              blurRadius: 12,
              offset: Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onPressed,
            child: Center(
              child: loading
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2.5,
                      ),
                    )
                  : Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 0.5,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

PreferredSizeWidget iqAppBar({
  required Widget title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  bool center = true,
}) {
  return AppBar(
    backgroundColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    foregroundColor: Colors.white,
    centerTitle: center,
    title: title,
    actions: actions,
    bottom: bottom,
    flexibleSpace: Stack(
      fit: StackFit.expand,
      children: [
        Container(decoration: const BoxDecoration(gradient: kHeaderGradient)),
        const GeoPattern(),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            height: 3,
            decoration: const BoxDecoration(gradient: kGoldGradient),
          ),
        ),
      ],
    ),
  );
}

InputDecoration iqInput(String hint, {Widget? suffix}) {
  OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    filled: true,
    fillColor: Colors.white,
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: b(kGold, 1),
    enabledBorder: b(kGold.withOpacity(0.6), 1),
    focusedBorder: b(kRoyal, 1.8),
  );
}

Widget iqLabel(String t) => Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          t,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: kRoyal,
          ),
        ),
      ),
    );

// المدة التي يعتبر بعدها الصديق غير متصل
const int kOfflineAfterSeconds = 20;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ShlonkumApp());
}

// ===================== الاشعارات (Firebase) =====================
@pragma('vm:entry-point')
Future<void> iqBackgroundHandler(RemoteMessage message) async {
  try {
    await Firebase.initializeApp();
  } catch (_) {}
}

class Push {
  static bool _ready = false;
  static bool _starting = false;
  static String lastError = '';

  // يهيئ Firebase ويطلب صلاحية الاشعارات ويسجل رمز هذا الجهاز على الخادم
  static Future<void> init() async {
    if (_ready || _starting) return;
    _starting = true;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(iqBackgroundHandler);
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission(alert: true, badge: true, sound: true);
      await _register(await fm.getToken());
      fm.onTokenRefresh.listen(_register);
      _ready = true;
    } catch (e) {
      lastError = '$e';
    }
    _starting = false;
  }

  static Future<void> _register(String? token) async {
    if (token == null || token.isEmpty) return;
    final me = LocalStore.personalNumber;
    if (me.isEmpty) return;
    try {
      await ApiClient.insertRow('devices', {
        'token': token,
        'personal_number': me,
      });
    } catch (_) {
      try {
        await ApiClient.updateRows(
          'devices',
          {'token': 'eq.$token'},
          {'personal_number': me},
        );
      } catch (_) {}
    }
  }
}

class ApiClient {
  // آخر عنوان نجح الاتصال به، يُجرَّب اولا في الطلبات التالية
  static int _preferred = 0;
  static int get preferredIndex => _preferred;

  // فرق الوقت بين ساعة الخادم وساعة هذا الهاتف (من ترويسة Date)
  static Duration _clockOffset = Duration.zero;
  static Duration get clockOffset => _clockOffset;

  static List<int> get _order => [
        _preferred,
        ...List.generate(kApiBaseUrls.length, (i) => i)
            .where((i) => i != _preferred),
      ];

  static Map<String, String> get _headers => {
        'apikey': kApiAnonKey,
        'Authorization': 'Bearer $kApiAnonKey',
        'Content-Type': 'application/json',
        'Prefer': 'return=representation',
      };

  static Uri _uri(String base, String table, [Map<String, String>? query]) {
    final u = Uri.parse('$base/rest/v1/$kTablePrefix$table');
    if (query == null || query.isEmpty) return u;
    return u.replace(queryParameters: query);
  }

  static String imageUrl(String name, int baseIndex) =>
      '${kApiBaseUrls[baseIndex]}/storage/v1/object/public/iq-images/$name';

  // يجرب العناوين بالترتيب، وينتقل للتالي فقط عند فشل الشبكة
  static Future<http.Response> _request(
    String method,
    String table,
    Map<String, String>? query, {
    Object? body,
  }) async {
    final errors = <String>[];
    for (final i in _order) {
      final base = kApiBaseUrls[i];
      try {
        final uri = _uri(base, table, query);
        final Future<http.Response> req;
        if (method == 'GET') {
          req = http.get(uri, headers: _headers);
        } else if (method == 'POST') {
          req = http.post(uri, headers: _headers, body: jsonEncode(body));
        } else {
          req = http.patch(uri, headers: _headers, body: jsonEncode(body));
        }
        final res = await req.timeout(const Duration(seconds: 10));
        _preferred = i;
        final d = res.headers['date'];
        if (d != null) {
          try {
            _clockOffset =
                HttpDate.parse(d).difference(DateTime.now().toUtc());
          } catch (_) {}
        }
        return res;
      } catch (e) {
        errors.add('[$base] $e');
      }
    }
    throw Exception(errors.join('\n'));
  }

  static Future<List> getRows(String table, Map<String, String> query) async {
    final res = await _request('GET', table, query);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}: ${res.body}');
    }
    final decoded = jsonDecode(res.body);
    if (decoded is List) return decoded;
    return [];
  }

  static Future<void> insertRow(String table, Object body) async {
    final res = await _request('POST', table, null, body: body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}: ${res.body}');
    }
  }

  // اضافة صف او اكثر وارجاع الصفوف المضافة
  static Future<List> insertReturning(String table, Object body) async {
    final res = await _request('POST', table, null, body: body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}: ${res.body}');
    }
    final d = jsonDecode(res.body);
    return d is List ? d : [];
  }

  static Future<void> updateRows(
    String table,
    Map<String, String> query,
    Map<String, dynamic> body,
  ) async {
    final res = await _request('PATCH', table, query, body: body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}: ${res.body}');
    }
  }

  // رفع صورة الى Supabase Storage وارجاع اسم الملف
  static Future<String> uploadImage(File file) async {
    final bytes = await file.readAsBytes();
    final isPng = file.path.toLowerCase().endsWith('.png');
    final ext = isPng ? 'png' : 'jpg';
    final name =
        '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(99999)}.$ext';
    final errors = <String>[];
    for (final i in _order) {
      final base = kApiBaseUrls[i];
      try {
        final res = await http
            .post(
              Uri.parse('$base/storage/v1/object/iq-images/$name'),
              headers: {
                'apikey': kApiAnonKey,
                'Authorization': 'Bearer $kApiAnonKey',
                'Content-Type': isPng ? 'image/png' : 'image/jpeg',
              },
              body: bytes,
            )
            .timeout(const Duration(seconds: 45));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          _preferred = i;
          return name;
        }
        errors.add('[$base] HTTP ${res.statusCode}: ${res.body}');
      } catch (e) {
        errors.add('[$base] $e');
      }
    }
    throw Exception(errors.join('\n'));
  }

  static const int maxFileBytes = 50 * 1024 * 1024;

  static String _mime(String ext) {
    const m = {
      'pdf': 'application/pdf',
      'doc': 'application/msword',
      'docx':
          'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
      'xls': 'application/vnd.ms-excel',
      'xlsx':
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
      'ppt': 'application/vnd.ms-powerpoint',
      'pptx':
          'application/vnd.openxmlformats-officedocument.presentationml.presentation',
      'txt': 'text/plain',
      'csv': 'text/csv',
      'zip': 'application/zip',
      'mp3': 'audio/mpeg',
      'm4a': 'audio/mp4',
      'aac': 'audio/aac',
      'wav': 'audio/wav',
      'ogg': 'audio/ogg',
      'opus': 'audio/opus',
      'amr': 'audio/amr',
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'mkv': 'video/x-matroska',
      '3gp': 'video/3gpp',
      'webm': 'video/webm',
    };
    return m[ext] ?? 'application/octet-stream';
  }

  // رفع ملف (مستند / صوت / فيديو) وارجاع "المخزن/اسم الملف"
  static Future<String> uploadFile(File file, String originalName) async {
    final bytes = await file.readAsBytes();
    var ext = originalName.contains('.')
        ? originalName.split('.').last.toLowerCase()
        : 'bin';
    ext = ext.replaceAll(RegExp(r'[^a-z0-9]'), '');
    if (ext.isEmpty || ext.length > 8) ext = 'bin';
    final name =
        '${DateTime.now().millisecondsSinceEpoch}_${Random().nextInt(99999)}.$ext';
    final errors = <String>[];
    for (final bucket in ['iq-files', 'iq-images']) {
      var reached = false;
      for (final i in _order) {
        final base = kApiBaseUrls[i];
        try {
          final res = await http
              .post(
                Uri.parse('$base/storage/v1/object/$bucket/$name'),
                headers: {
                  'apikey': kApiAnonKey,
                  'Authorization': 'Bearer $kApiAnonKey',
                  'Content-Type': _mime(ext),
                },
                body: bytes,
              )
              .timeout(const Duration(seconds: 180));
          reached = true;
          if (res.statusCode >= 200 && res.statusCode < 300) {
            _preferred = i;
            return '$bucket/$name';
          }
          errors.add('[$base/$bucket] HTTP ${res.statusCode}: ${res.body}');
        } catch (e) {
          errors.add('[$base/$bucket] $e');
        }
      }
      if (!reached) break;
    }
    throw Exception(errors.join('\n'));
  }

  // اول عنوان يعمل لتنزيل الملف
  static Future<String> resolveFileUrl(String path) async {
    var first = '';
    for (final i in _order) {
      final url = '${kApiBaseUrls[i]}/storage/v1/object/public/$path';
      if (first.isEmpty) first = url;
      try {
        final r = await http
            .get(Uri.parse(url), headers: {'Range': 'bytes=0-0'})
            .timeout(const Duration(seconds: 8));
        if (r.statusCode == 200 || r.statusCode == 206) return url;
      } catch (_) {}
    }
    return first;
  }
}

// هل الصديق متصل الان: متصل فقط اذا آخر ظهور له خلال 20 ثانية
bool presenceOnline(Map? p) {
  if (p == null) return false;
  if (p['is_online'] != true) return false;
  final ls = DateTime.tryParse((p['last_seen'] ?? '').toString());
  if (ls == null) return false;
  final now = DateTime.now().toUtc().add(ApiClient.clockOffset);
  return now.difference(ls.toUtc()).inSeconds < kOfflineAfterSeconds;
}

// يرسل نبضة كل 5 ثوانٍ وانت داخل التطبيق، ويوقفها عند الخروج منه
class Presence with WidgetsBindingObserver {
  static final Presence _i = Presence._();
  Presence._();

  Timer? _t;
  bool _started = false;

  static void start() {
    if (_i._started) return;
    _i._started = true;
    WidgetsBinding.instance.addObserver(_i);
    _i._beat();
    _i._run();
  }

  void _run() {
    _t?.cancel();
    _t = Timer.periodic(const Duration(seconds: 5), (_) => _beat());
  }

  Future<void> _beat({bool online = true}) async {
    final me = LocalStore.personalNumber;
    if (me.length != 9) return;
    try {
      await ApiClient.updateRows(
        'profiles',
        {'personal_number': 'eq.$me'},
        {
          'is_online': online,
          'last_seen': DateTime.now().toUtc().toIso8601String(),
        },
      );
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _beat();
      _run();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _t?.cancel();
      _beat(online: false);
    }
  }
}

// صوت واهتزاز عند وصول رسالة (والتطبيق مفتوح)
class Alerts {
  static final AudioPlayer _player = AudioPlayer();
  static Uint8List? _wav;

  // نغمة قصيرة من نوتتين تُولَّد داخل التطبيق بدون ملف صوت
  static Uint8List _makeWav() {
    const rate = 22050;
    final n = (rate * 0.45).toInt();
    final b = ByteData(44 + n * 2);
    void tag(int o, String s) {
      for (var i = 0; i < s.length; i++) {
        b.setUint8(o + i, s.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    b.setUint32(4, 36 + n * 2, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    b.setUint32(16, 16, Endian.little);
    b.setUint16(20, 1, Endian.little);
    b.setUint16(22, 1, Endian.little);
    b.setUint32(24, rate, Endian.little);
    b.setUint32(28, rate * 2, Endian.little);
    b.setUint16(32, 2, Endian.little);
    b.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    b.setUint32(40, n * 2, Endian.little);
    for (var i = 0; i < n; i++) {
      final t = i / rate;
      final first = t < 0.2;
      final local = first ? t : t - 0.2;
      final f = first ? 880.0 : 1318.5;
      final env = exp(-7 * local);
      final v = (sin(2 * pi * f * t) * env * 0.7 * 32767).toInt();
      b.setInt16(44 + i * 2, v, Endian.little);
    }
    return b.buffer.asUint8List();
  }

  static Future<void> ping() async {
    try {
      await Vibration.vibrate(duration: 300);
    } catch (_) {
      try {
        await HapticFeedback.vibrate();
      } catch (_) {}
    }
    try {
      _wav ??= _makeWav();
      await _player.play(BytesSource(_wav!));
    } catch (_) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }
  }
}

class LocalStore {
  static String name = '';
  static String password = '';
  static String personalNumber = '';
  static String status = '';
  static String photoPath = '';
  static String photoName = '';
  static String photoSyncedPath = '';
  static List contacts = [];
  static List messages = [];

  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('name', name);
    await p.setString('password', password);
    await p.setString('personalNumber', personalNumber);
    await p.setString('status', status);
    await p.setString('photoPath', photoPath);
    await p.setString('photoName', photoName);
    await p.setString('photoSyncedPath', photoSyncedPath);
    await p.setString('contacts', jsonEncode(contacts));
    await p.setString('messages', jsonEncode(messages));
  }

  static Future<bool> load() async {
    final p = await SharedPreferences.getInstance();
    name = p.getString('name') ?? '';
    password = p.getString('password') ?? '';
    personalNumber = p.getString('personalNumber') ?? '';
    status = p.getString('status') ?? '';
    photoPath = p.getString('photoPath') ?? '';
    photoName = p.getString('photoName') ?? '';
    photoSyncedPath = p.getString('photoSyncedPath') ?? '';
    try {
      final c = p.getString('contacts');
      if (c != null && c.isNotEmpty) contacts = jsonDecode(c) as List;
      final m = p.getString('messages');
      if (m != null && m.isNotEmpty) messages = jsonDecode(m) as List;
    } catch (_) {}
    return personalNumber.length == 9 && name.isNotEmpty;
  }
}

// آخر رسالة قرأتها في كل مجموعة (لحساب الرسائل غير المقروءة)
class GroupSeen {
  static Map<String, int> _m = {};
  static bool _loaded = false;

  static Future<void> _ensure() async {
    if (_loaded) return;
    final p = await SharedPreferences.getInstance();
    try {
      final s = p.getString('groupSeen');
      if (s != null && s.isNotEmpty) {
        final d = jsonDecode(s) as Map;
        _m = d.map((k, v) => MapEntry(k.toString(), (v as num).toInt()));
      }
    } catch (_) {}
    _loaded = true;
  }

  static Future<Map<String, int>> all() async {
    await _ensure();
    return Map<String, int>.from(_m);
  }

  static Future<void> set(int gid, int id) async {
    await _ensure();
    if ((_m['$gid'] ?? -1) >= id) return;
    _m['$gid'] = id;
    final p = await SharedPreferences.getInstance();
    await p.setString('groupSeen', jsonEncode(_m));
  }
}

// ===================== الايموجي والملصقات =====================

class EmojiTab {
  final String title;
  final List<String> items;
  const EmojiTab(this.title, this.items);
}

const List<EmojiTab> kEmojiTabs = [
  EmojiTab('😀 وجوه', [
    '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣',
    '😊', '😇', '🙂', '😉', '😍', '😘', '😋', '😜',
    '🤔', '😎', '😴', '😢', '😭', '😡', '😱', '🙄',
    '😏', '😌', '😔', '😞', '😤', '😳', '🤗', '🤐',
  ]),
  EmojiTab('❤️ قلوب وأيدي', [
    '❤️', '💙', '💚', '💛', '🧡', '💜', '🖤', '💔',
    '💕', '💖', '👍', '👎', '👏', '🙏', '🤝', '✌️',
    '👋', '💪', '🤲', '👌', '🙌', '✋', '👀', '🔥',
  ]),
  EmojiTab('🍵 طعام', [
    '☕', '🍵', '🍞', '🍚', '🍗', '🍖', '🍕', '🍔',
    '🍟', '🍉', '🍇', '🍎', '🍌', '🍊', '🍋', '🥛',
    '🍯', '🍰', '🍪', '🍫', '🍦', '🥗', '🌶️', '🍽️',
  ]),
  EmojiTab('⚽ متفرقات', [
    '⚽', '🏀', '🏈', '🎾', '🏐', '🏆', '🥇', '🎮',
    '🎵', '🎶', '🎉', '🎊', '🎁', '🚗', '✈️', '🌙',
    '⭐', '☀️', '🌧️', '🌴', '🕌', '🇮🇶', '📍', '💯',
  ]),
];

class IqSticker {
  final String text;
  final String emoji;
  final Color color;
  const IqSticker(this.text, this.emoji, this.color);
}

const List<IqSticker> kStickers = [
  IqSticker('شلونك؟', '🤝', kRoyal),
  IqSticker('هلا والله', '👋', Color(0xFF16A085)),
  IqSticker('شكو ماكو؟', '☕', Color(0xFF8E4A1F)),
  IqSticker('يا هلا', '🎉', Color(0xFFE67E22)),
  IqSticker('حبيبي', '❤️', Color(0xFFC0392B)),
  IqSticker('گلبي', '💙', kRoyal),
  IqSticker('عاشت ايدك', '👏', Color(0xFF27AE60)),
  IqSticker('تدلل', '👑', kGold),
  IqSticker('تسلم', '🙏', Color(0xFF2C3E50)),
  IqSticker('ما قصرت', '💪', Color(0xFF8E44AD)),
  IqSticker('يابه', '😮', Color(0xFFE67E22)),
  IqSticker('عاش', '🔥', Color(0xFFC0392B)),
  IqSticker('خوش ولد', '😎', kRoyal),
  IqSticker('فدوه', '🥰', Color(0xFFD35486)),
  IqSticker('لا تزعل', '🥺', Color(0xFF16A085)),
  IqSticker('الله كريم', '🤲', Color(0xFF2C3E50)),
  IqSticker('ان شاء الله', '🌙', Color(0xFF1B3A8F)),
  IqSticker('بالعافية', '🍽️', Color(0xFF27AE60)),
  IqSticker('چاي وكعدة', '🍵', Color(0xFF8E4A1F)),
  IqSticker('صباح الخير', '☀️', Color(0xFFE6A100)),
  IqSticker('تصبح على خير', '🌙', Color(0xFF2C3E50)),
  IqSticker('الله يسلمك', '🤝', Color(0xFF16A085)),
  IqSticker('يا وجه الخير', '😊', Color(0xFFE67E22)),
  IqSticker('ماكو مثلك', '🌟', kGold),
  IqSticker('عراقي وافتخر', '🇮🇶', Color(0xFFC0392B)),
];

IqSticker? findSticker(String text) {
  for (final s in kStickers) {
    if (s.text == text) return s;
  }
  return null;
}

Widget stickerCard(IqSticker s) {
  return Container(
    padding: const EdgeInsets.all(6),
    decoration: BoxDecoration(
      color: s.color,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: kGold, width: 2),
    ),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(s.emoji, style: const TextStyle(fontSize: 32)),
        const SizedBox(height: 4),
        Text(
          s.text,
          maxLines: 2,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    ),
  );
}

class StickerPanel extends StatefulWidget {
  final void Function(String) onEmoji;
  final void Function(IqSticker) onSticker;
  const StickerPanel({
    super.key,
    required this.onEmoji,
    required this.onSticker,
  });

  @override
  State<StickerPanel> createState() => _StickerPanelState();
}

class _StickerPanelState extends State<StickerPanel> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final last = kEmojiTabs.length;
    return Container(
      height: 280,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: kGold, width: 1.5)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 46,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                for (int i = 0; i <= last; i++)
                  Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                    child: ChoiceChip(
                      label: Text(
                        i < last ? kEmojiTabs[i].title : '🇮🇶 ملصقات عراقية',
                      ),
                      selected: _tab == i,
                      selectedColor: kGoldLight,
                      backgroundColor: kBeige,
                      side: const BorderSide(color: kGold),
                      onSelected: (_) => setState(() => _tab = i),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: _tab < last
                ? GridView.count(
                    crossAxisCount: 8,
                    padding: const EdgeInsets.all(6),
                    children: [
                      for (final e in kEmojiTabs[_tab].items)
                        InkWell(
                          onTap: () => widget.onEmoji(e),
                          child: Center(
                            child:
                                Text(e, style: const TextStyle(fontSize: 26)),
                          ),
                        ),
                    ],
                  )
                : GridView.count(
                    crossAxisCount: 3,
                    padding: const EdgeInsets.all(8),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    childAspectRatio: 1.15,
                    children: [
                      for (final s in kStickers)
                        GestureDetector(
                          onTap: () => widget.onSticker(s),
                          child: stickerCard(s),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

// ===================== عناصر عامة =====================

class IshtarWatermark extends StatelessWidget {
  const IshtarWatermark({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.12,
          child: Image.asset(
            'assets/ishtar_gate.jfif',
            fit: BoxFit.cover,
            errorBuilder: (c, e, s) => const SizedBox(),
          ),
        ),
      ),
    );
  }
}

class CreatorWatermark extends StatelessWidget {
  const CreatorWatermark({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.only(bottom: 8, top: 16),
      child: Text(
        'Created by: Atheer Sami',
        style: TextStyle(
          color: Color(0xFF1B3A8F),
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.5,
        ),
        textAlign: TextAlign.center,
      ),
    );
  }
}

class ShlonkumApp extends StatelessWidget {
  const ShlonkumApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'شلونكم چات - IQ',
      theme: ThemeData(
        primaryColor: kRoyal,
        colorScheme: ColorScheme.fromSeed(seedColor: kRoyal),
        scaffoldBackgroundColor: kBeige,
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: kNight,
          contentTextStyle: TextStyle(color: Colors.white),
        ),
        useMaterial3: true,
      ),
      builder: (context, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
      home: const SplashGate(),
    );
  }
}

class SplashGate extends StatefulWidget {
  const SplashGate({super.key});

  @override
  State<SplashGate> createState() => _SplashGateState();
}

class _SplashGateState extends State<SplashGate> {
  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    await Future.delayed(const Duration(milliseconds: 500));
    final has = await LocalStore.load();
    if (!mounted) return;
    if (has) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const Screen4Contacts()),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const Screen1Register()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: kHeaderGradient),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const GeoPattern(),
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (c, v, child) => Opacity(
                  opacity: v,
                  child: Transform.scale(scale: 0.88 + 0.12 * v, child: child),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ArchFrame(
                      width: 130,
                      height: 150,
                      child: Padding(
                        padding: const EdgeInsets.all(18),
                        child: Image.asset(
                          'assets/iraq_map.png',
                          fit: BoxFit.contain,
                          errorBuilder: (c, e, s) =>
                              const Icon(Icons.map, size: 60, color: kRoyal),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    const Text(
                      'شلونكم چات',
                      style: TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'IQ',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: kGoldLight,
                        letterSpacing: 8,
                      ),
                    ),
                    const SizedBox(height: 24),
                    const SizedBox(width: 120, child: OrnamentDivider()),
                    const SizedBox(height: 12),
                    const SizedBox(
                      width: 26,
                      height: 26,
                      child: CircularProgressIndicator(
                        color: kGold,
                        strokeWidth: 2.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

bool isStrongPassword(String p) {
  if (p.length < 8) return false;
  final hasUpper = p.contains(RegExp(r'[A-Z]'));
  final hasDigit = p.contains(RegExp(r'[0-9]'));
  final hasSpecial = p.contains(RegExp(r'[!@#$%^&*(),.?":{}|<>]'));
  return hasUpper && hasDigit && hasSpecial;
}

String generatePersonalNumber() {
  final r = Random.secure();
  return (100000000 + r.nextInt(900000000)).toString();
}

class Screen1Register extends StatefulWidget {
  const Screen1Register({super.key});

  @override
  State<Screen1Register> createState() => _Screen1RegisterState();
}

class _Screen1RegisterState extends State<Screen1Register> {
  final _name = TextEditingController();
  final _pass = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String _msg = '';

  @override
  void dispose() {
    _name.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    final name = _name.text.trim();
    final pass = _pass.text.trim();
    if (name.isEmpty) {
      setState(() => _msg = 'سجل اسمك اولا');
      return;
    }
    if (!isStrongPassword(pass)) {
      setState(() => _msg = 'كلمة المرور ضعيفة - راجع الملاحظة بالاسفل');
      return;
    }

    setState(() {
      _loading = true;
      _msg = '';
    });

    await LocalStore.load();
    String num = '';
    bool isReturning = false;

    // 1) حساب محفوظ على الجهاز بنفس الاسم وكلمة المرور
    if (LocalStore.name == name &&
        LocalStore.password == pass &&
        LocalStore.personalNumber.length == 9) {
      num = LocalStore.personalNumber;
      isReturning = true;
    }

    // 2) الخادم
    try {
      final rows = await ApiClient.getRows('profiles', {
        'select': 'personal_number,status',
        'name': 'eq.$name',
        'password_hash': 'eq.$pass',
        'limit': '1',
      });

      if (rows.isNotEmpty) {
        final serverNum = (rows[0]['personal_number'] ?? '').toString().trim();
        if (serverNum.length == 9) {
          num = serverNum; // رقم الخادم هو المرجع
          LocalStore.status = (rows[0]['status'] ?? '').toString();
          isReturning = true;
        }
      } else if (isReturning) {
        // الحساب موجود محليا وغير موجود بالخادم: ارفعه بنفس الرقم
        try {
          await ApiClient.insertRow('profiles', {
            'name': name,
            'password_hash': pass,
            'personal_number': num,
            'status': LocalStore.status,
            'is_online': true,
            'last_seen': DateTime.now().toUtc().toIso8601String(),
          });
        } catch (_) {}
      } else {
        // حساب جديد فعلا
        num = generatePersonalNumber();
        for (int i = 0; i < 5; i++) {
          final ex = await ApiClient.getRows('profiles', {
            'select': 'personal_number',
            'personal_number': 'eq.$num',
            'limit': '1',
          });
          if (ex.isEmpty) break;
          num = generatePersonalNumber();
        }
        await ApiClient.insertRow('profiles', {
          'name': name,
          'password_hash': pass,
          'personal_number': num,
          'status': LocalStore.status,
          'is_online': true,
          'last_seen': DateTime.now().toUtc().toIso8601String(),
        });
      }
    } catch (e) {
      if (num.isEmpty) {
        // لا حساب محلي ولا وصول للخادم: لا نولّد رقما جديدا ابدا
        if (mounted) {
          setState(() {
            _loading = false;
            _msg =
                'تعذر الاتصال بالخادم. اول تسجيل او الدخول من جهاز جديد يحتاج اتصالا بالخادم. حاول لاحقا.\n$e';
          });
        }
        return;
      }
      // يوجد رقم محلي: نكمل به دون الخادم
    }

    LocalStore.name = name;
    LocalStore.password = pass;
    LocalStore.personalNumber = num;
    await LocalStore.save();

    if (!mounted) return;
    setState(() => _loading = false);
    if (isReturning) {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const Screen4Contacts()),
      );
    } else {
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => Screen2PersonalNumber(number: num)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBeige,
      body: SingleChildScrollView(
        child: Column(
          children: [
            Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                gradient: kHeaderGradient,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(40)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x551B3A8F),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(40)),
                child: Stack(
                  alignment: Alignment.topCenter,
                  children: [
                    const GeoPattern(),
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 0,
                      child: Container(
                        height: 4,
                        decoration: const BoxDecoration(gradient: kGoldGradient),
                      ),
                    ),
                    SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 18, 24, 30),
                        child: Column(
                          children: [
                            ArchFrame(
                              width: 120,
                              height: 140,
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(9, 24, 9, 9),
                                child: Image.asset(
                                  'assets/iraq_map.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (c, e, s) => const Icon(
                                    Icons.map,
                                    size: 60,
                                    color: kRoyal,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            const Text(
                              'شلونكم چات - IQ',
                              style: TextStyle(
                                fontSize: 32,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'تطبيق تواصل اجتماعي عراقي',
                              style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: kGoldLight,
                              ),
                            ),
                            const SizedBox(height: 10),
                            const FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                'سجل بدون رقم تلفون او ايميل واحصل على رقم شخصي',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                  color: Colors.white,
                                  shadows: [
                                    Shadow(
                                      color: Color(0x66000000),
                                      blurRadius: 4,
                                      offset: Offset(0, 1),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 26, 24, 16),
              child: Column(
                children: [
                  iqLabel('سجل اسمك'),
                  TextField(
                    controller: _name,
                    decoration: iqInput('اسم المستخدم ( عربي او انكليزي )'),
                  ),
                  const SizedBox(height: 18),
                  iqLabel('انشاء كلمة مرور قوية'),
                  TextField(
                    controller: _pass,
                    obscureText: _obscure,
                    textDirection: TextDirection.ltr,
                    decoration: iqInput(
                      'Password',
                      suffix: IconButton(
                        icon: Icon(
                          _obscure ? Icons.visibility : Icons.visibility_off,
                          color: kRoyal,
                        ),
                        onPressed: () => setState(() => _obscure = !_obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF8E6),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: kGold.withOpacity(0.5)),
                    ),
                    child: const Text(
                      'كلمة المرور يجب ان تكون 8 احرف، وتحتوي على حرف كبير ورقم وحرف خاص',
                      style: TextStyle(fontSize: 13, color: Colors.black54),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 22),
                  GradientButton(
                    label: 'تسجيل',
                    loading: _loading,
                    onPressed: _loading ? null : _register,
                  ),
                  const SizedBox(height: 10),
                  if (_msg.isNotEmpty)
                    Text(
                      _msg,
                      style: const TextStyle(color: Colors.red),
                      textAlign: TextAlign.center,
                    ),
                  const OrnamentDivider(),
                  const CreatorWatermark(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class Screen2PersonalNumber extends StatelessWidget {
  final String number;
  const Screen2PersonalNumber({super.key, required this.number});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBeige,
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          const IshtarWatermark(),
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  ArchFrame(
                    width: 100,
                    height: 118,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Image.asset(
                        'assets/iraq_map.png',
                        fit: BoxFit.contain,
                        errorBuilder: (c, e, s) =>
                            const Icon(Icons.map, size: 50, color: kRoyal),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'شلونكم چات - IQ',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: kRoyal,
                    ),
                  ),
                  const OrnamentDivider(),
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFEDED),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.red.withOpacity(0.3)),
                    ),
                    child: const Text(
                      'احفظ رقمك الشخصي فمن خلاله تضيف جهات اتصالك ويضيفونك',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: Colors.red,
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  const SizedBox(height: 24),
                  GoldCard(
                    padding: EdgeInsets.zero,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration:
                                const BoxDecoration(gradient: kHeaderGradient),
                            child: const Text(
                              'بطاقة الرقم الشخصي',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: kGoldLight,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 24),
                            child: Column(
                              children: [
                                SelectableText(
                                  number,
                                  style: const TextStyle(
                                    fontSize: 38,
                                    fontWeight: FontWeight.bold,
                                    color: kRoyal,
                                    letterSpacing: 4,
                                  ),
                                  textDirection: TextDirection.ltr,
                                ),
                                const SizedBox(height: 6),
                                const Text(
                                  'اضغط مطولا للنسخ',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.black45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 28),
                  GradientButton(
                    label: 'ادخل',
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const Screen3Profile()),
                    ),
                  ),
                  const SizedBox(height: 10),
                  const CreatorWatermark(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class Screen3Profile extends StatefulWidget {
  final bool edit;
  const Screen3Profile({super.key, this.edit = false});

  @override
  State<Screen3Profile> createState() => _Screen3ProfileState();
}

class _Screen3ProfileState extends State<Screen3Profile> {
  final _status = TextEditingController();
  final _nameCtrl = TextEditingController();
  bool _loading = false;
  XFile? _picked;

  @override
  void initState() {
    super.initState();
    _status.text = LocalStore.status;
    _nameCtrl.text = LocalStore.name;
  }

  @override
  void dispose() {
    _status.dispose();
    _nameCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picker = ImagePicker();
    final f = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 70,
    );
    if (f != null) {
      setState(() => _picked = f);
      LocalStore.photoPath = f.path;
      await LocalStore.save();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تغيير الصورة الشخصية')),
        );
      }
    }
  }

  Future<void> _save() async {
    String newName = LocalStore.name;
    if (widget.edit) {
      newName = _nameCtrl.text.trim();
      if (newName.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اكتب اسم المستخدم')),
        );
        return;
      }
    }
    setState(() => _loading = true);
    final status = _status.text.trim();
    final body = <String, dynamic>{'status': status};
    if (widget.edit) body['name'] = newName;
    bool ok = true;
    try {
      await ApiClient.updateRows(
        'profiles',
        {'personal_number': 'eq.${LocalStore.personalNumber}'},
        body,
      );
    } catch (_) {
      ok = false;
    }
    if (widget.edit && !ok) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر الحفظ، تحقق من الاتصال بالانترنت')),
      );
      return;
    }
    LocalStore.status = status;
    if (widget.edit) LocalStore.name = newName;
    await LocalStore.save();
    if (ProfilePhoto.pending) {
      final photoOk = await ProfilePhoto.sync();
      if (!photoOk && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تم الحفظ لكن تعذر رفع الصورة، سيعاد المحاولة تلقائيا'),
          ),
        );
      }
    }
    if (!mounted) return;
    setState(() => _loading = false);
    if (widget.edit) {
      Navigator.pop(context, true);
      return;
    }
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (_) => const Screen4Contacts()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activePath = _picked?.path ?? LocalStore.photoPath;
    final hasPhoto = activePath.isNotEmpty && File(activePath).existsSync();
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(
        title: Text(
          widget.edit ? 'تعديل الملف الشخصي' : 'انشاء ملفك الشخصي',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          const IshtarWatermark(),
          SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: _pickPhoto,
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: const BoxDecoration(
                          gradient: kGoldGradient,
                          shape: BoxShape.circle,
                        ),
                        child: CircleAvatar(
                          radius: 58,
                          backgroundColor: kRoyal,
                          backgroundImage:
                              hasPhoto ? FileImage(File(activePath)) : null,
                          child: hasPhoto
                              ? null
                              : const Icon(
                                  Icons.person,
                                  size: 60,
                                  color: Colors.white,
                                ),
                        ),
                      ),
                      Positioned(
                        bottom: 2,
                        left: 2,
                        child: Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: kGold,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 18,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Text(
                  'اضغط على الصورة لتغييرها',
                  style: TextStyle(fontSize: 12, color: Colors.black54),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: GoldCard(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        widget.edit
                            ? TextField(
                                controller: _nameCtrl,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: kRoyal,
                                ),
                                decoration:
                                    iqInput('اسم المستخدم ( عربي او انكليزي )'),
                              )
                            : Text(
                                LocalStore.name,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.bold,
                                  color: kRoyal,
                                ),
                              ),
                        const SizedBox(height: 4),
                        Text(
                          LocalStore.personalNumber,
                          style: const TextStyle(
                            fontSize: 18,
                            color: Colors.black54,
                            letterSpacing: 2,
                          ),
                          textDirection: TextDirection.ltr,
                        ),
                      ],
                    ),
                  ),
                ),
                const OrnamentDivider(),
                iqLabel('سجل حالتك'),
                TextField(
                  controller: _status,
                  maxLines: 3,
                  decoration: iqInput('مثال: شلونكم، انا موجود'),
                ),
                const SizedBox(height: 22),
                GradientButton(
                  label: 'حفظ',
                  loading: _loading,
                  onPressed: _loading ? null : _save,
                ),
                const SizedBox(height: 20),
                const CreatorWatermark(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// رفع صورتي الشخصية الى الخادم حتى تظهر عند اصدقائي
class ProfilePhoto {
  static bool _running = false;
  static String _lastPath = '';
  static String _lastName = '';

  static bool get pending =>
      LocalStore.photoPath.isNotEmpty &&
      LocalStore.photoPath != LocalStore.photoSyncedPath;

  static Future<bool> sync() async {
    if (!pending) return true;
    if (_running) return false;
    _running = true;
    try {
      final path = LocalStore.photoPath;
      final f = File(path);
      if (!await f.exists()) return false;
      String name = _lastName;
      if (_lastPath != path || name.isEmpty) {
        name = await ApiClient.uploadImage(f);
        _lastPath = path;
        _lastName = name;
      }
      await ApiClient.updateRows(
        'profiles',
        {'personal_number': 'eq.${LocalStore.personalNumber}'},
        {'photo_name': name},
      );
      LocalStore.photoName = name;
      LocalStore.photoSyncedPath = path;
      await LocalStore.save();
      return true;
    } catch (_) {
      return false;
    } finally {
      _running = false;
    }
  }
}

// صورة شخصية دائرية (صورة الصديق او الرمز الافتراضي)
class UserAvatar extends StatelessWidget {
  final String photo;
  final double radius;
  final Color bg;
  const UserAvatar({
    super.key,
    this.photo = '',
    this.radius = 20,
    this.bg = kRoyal,
  });

  @override
  Widget build(BuildContext context) {
    if (photo.isEmpty) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: bg,
        child: Icon(Icons.person, color: Colors.white, size: radius * 1.1),
      );
    }
    final d = radius * 2;
    return ClipOval(
      child: SizedBox(
        width: d,
        height: d,
        child: RemoteImage(name: photo, width: d, height: d),
      ),
    );
  }
}

class RemoteImage extends StatefulWidget {
  final String name;
  final double? width;
  final double? height;
  final BoxFit fit;

  const RemoteImage({
    super.key,
    required this.name,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
  });

  @override
  State<RemoteImage> createState() => _RemoteImageState();
}

class _RemoteImageState extends State<RemoteImage> {
  int _tries = 0;
  late final int _start = ApiClient.preferredIndex;

  Widget _box(Widget child) => SizedBox(
        width: widget.width,
        height: widget.height ?? 100,
        child: Center(child: child),
      );

  @override
  Widget build(BuildContext context) {
    final idx = (_start + _tries) % kApiBaseUrls.length;
    return Image.network(
      ApiClient.imageUrl(widget.name, idx),
      key: ValueKey('${widget.name}_$idx'),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      loadingBuilder: (c, child, p) =>
          p == null ? child : _box(const CircularProgressIndicator(strokeWidth: 2)),
      errorBuilder: (c, e, s) {
        if (_tries < kApiBaseUrls.length - 1) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted && _tries < kApiBaseUrls.length - 1) {
              setState(() => _tries++);
            }
          });
          return _box(const CircularProgressIndicator(strokeWidth: 2));
        }
        return Container(
          width: widget.width,
          height: widget.height ?? 100,
          color: Colors.black12,
          child: const Center(child: Icon(Icons.broken_image)),
        );
      },
    );
  }
}

// ===================== شاشة الاصدقاء والمجموعات =====================

class Screen4Contacts extends StatefulWidget {
  const Screen4Contacts({super.key});

  @override
  State<Screen4Contacts> createState() => _Screen4ContactsState();
}

class _Screen4ContactsState extends State<Screen4Contacts>
    with SingleTickerProviderStateMixin {
  List _contacts = [];
  List _groups = [];
  bool _loading = true;
  bool _inChat = false;
  bool _busy = false;
  int _prevUnread = -1;
  Timer? _timer;
  late final TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 3, vsync: this);
    _tab.addListener(() {
      if (mounted) setState(() {});
    });
    Presence.start();
    ProfilePhoto.sync();
    Push.init();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_inChat && !_busy) _load(silent: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tab.dispose();
    super.dispose();
  }

  void _snack(String t, {int seconds = 3}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), duration: Duration(seconds: seconds)),
    );
  }

  void _notifyNew() {
    Alerts.ping();
    _snack('وصلتك رسالة جديدة', seconds: 2);
  }

  Future<void> _load({bool silent = false}) async {
    if (_busy) return;
    _busy = true;
    if (!silent && mounted) setState(() => _loading = true);
    final me = LocalStore.personalNumber;
    int total = 0;
    try {
      final res = await ApiClient.getRows('contacts', {
        'select': 'friend_number',
        'owner_number': 'eq.$me',
      });
      final nums = <String>[];
      for (final e in res) {
        final n = (e['friend_number'] ?? '').toString().trim();
        if (n.isNotEmpty && !nums.contains(n)) nums.add(n);
      }

      // الرسائل غير المقروءة (للعداد وللتعرف على من راسلني ولم اضفه)
      final unreadRows = await ApiClient.getRows('messages', {
        'select': 'sender_number',
        'receiver_number': 'eq.$me',
        'is_read': 'eq.false',
      });
      final counts = <String, int>{};
      for (final r in unreadRows) {
        final s = (r['sender_number'] ?? '').toString();
        if (s.isNotEmpty) counts[s] = (counts[s] ?? 0) + 1;
      }
      for (final s in counts.keys) {
        if (!nums.contains(s)) {
          nums.add(s);
          try {
            await ApiClient.insertRow('contacts', {
              'owner_number': me,
              'friend_number': s,
            });
          } catch (_) {}
        }
      }

      final profMap = <String, Map>{};
      if (nums.isNotEmpty) {
        final profs = await ApiClient.getRows('profiles', {
          'select': 'name,personal_number,is_online,last_seen,status',
          'personal_number': 'in.(${nums.join(',')})',
        });
        for (final p in profs) {
          profMap[(p['personal_number'] ?? '').toString()] =
              Map.from(p as Map);
        }
      }

      // صور الاصدقاء (في طلب منفصل حتى لا تتعطل القائمة اذا لم يُشغَّل كود SQL)
      final photos = <String, String>{};
      for (final c in _contacts) {
        final cn = (c['friend_number'] ?? '').toString();
        final cp = (c['photo'] ?? '').toString();
        if (cn.isNotEmpty && cp.isNotEmpty) photos[cn] = cp;
      }
      if (nums.isNotEmpty) {
        try {
          final pr = await ApiClient.getRows('profiles', {
            'select': 'personal_number,photo_name',
            'personal_number': 'in.(${nums.join(',')})',
          });
          for (final p in pr) {
            final pn = (p['personal_number'] ?? '').toString();
            final ph = (p['photo_name'] ?? '').toString();
            if (pn.isEmpty) continue;
            if (ph.isEmpty) {
              photos.remove(pn);
            } else {
              photos[pn] = ph;
            }
          }
        } catch (_) {}
      }

      final merged = [];
      for (final n in nums) {
        final p = profMap[n];
        merged.add({
          'name': (p?['name'] ?? 'صديق').toString(),
          'friend_number': n,
          'is_online': presenceOnline(p),
          'status': (p?['status'] ?? '').toString(),
          'photo': photos[n] ?? '',
          'unread': counts[n] ?? 0,
        });
      }
      merged.sort(
        (a, b) => (b['unread'] as int).compareTo(a['unread'] as int),
      );
      _contacts = merged;
      LocalStore.contacts = merged;
      await LocalStore.save();

      total += counts.values.fold<int>(0, (a, b) => a + b);
    } catch (_) {
      if (_contacts.isEmpty) _contacts = List.from(LocalStore.contacts);
    }

    // المجموعات (منفصلة حتى لا تتعطل قائمة الاصدقاء اذا لم يُشغَّل كود SQL)
    try {
      final mem = await ApiClient.getRows('group_members', {
        'select': 'group_id',
        'member_number': 'eq.$me',
      });
      final ids = <int>[];
      for (final e in mem) {
        final g = int.tryParse('${e['group_id']}');
        if (g != null && !ids.contains(g)) ids.add(g);
      }
      final groups = [];
      if (ids.isNotEmpty) {
        final gs = await ApiClient.getRows('groups', {
          'select': 'id,name,creator_number',
          'id': 'in.(${ids.join(',')})',
          'order': 'id.asc',
        });
        final seen = await GroupSeen.all();
        int minSeen = seen['${ids.first}'] ?? 0;
        for (final g in ids) {
          final s = seen['$g'] ?? 0;
          if (s < minSeen) minSeen = s;
        }
        final msgs = await ApiClient.getRows('messages', {
          'select': 'id,group_id',
          'group_id': 'in.(${ids.join(',')})',
          'sender_number': 'neq.$me',
          'id': 'gt.$minSeen',
        });
        final gcounts = <int, int>{};
        final firstMax = <int, int>{};
        for (final m in msgs) {
          final gid = int.tryParse('${m['group_id']}');
          final id = int.tryParse('${m['id']}');
          if (gid == null || id == null) continue;
          final last = seen['$gid'];
          if (last == null) {
            firstMax[gid] = max(firstMax[gid] ?? 0, id);
          } else if (id > last) {
            gcounts[gid] = (gcounts[gid] ?? 0) + 1;
          }
        }
        // مجموعة جديدة بالنسبة لي: لا نعتبر رسائلها القديمة غير مقروءة
        for (final g in ids) {
          if (seen['$g'] == null) {
            await GroupSeen.set(g, firstMax[g] ?? 0);
          }
        }
        for (final g in gs) {
          final gid = int.tryParse('${g['id']}') ?? 0;
          groups.add({
            'id': gid,
            'name': (g['name'] ?? 'مجموعة').toString(),
            'unread': gcounts[gid] ?? 0,
          });
        }
        total += gcounts.values.fold<int>(0, (a, b) => a + b);
      }
      _groups = groups;
    } catch (_) {}

    if (_prevUnread >= 0 && total > _prevUnread && mounted) {
      _notifyNew();
    }
    _prevUnread = total;

    _busy = false;
    if (!mounted) return;
    setState(() => _loading = false);
  }

  Future<void> _addFriend() async {
    final ctrl = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('إضافة صديق'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          maxLength: 9,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            hintText: 'اكتب الرقم الشخصي - 9 ارقام',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, ctrl.text.trim()),
            child: const Text('بحث'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (result == null) return;
    if (result.length != 9) {
      _snack('اكتب رقم شخصي صحيح - 9 ارقام');
      return;
    }
    if (result == LocalStore.personalNumber) {
      _snack('هذا رقمك انت');
      return;
    }

    Map? found;
    try {
      final r = await ApiClient.getRows('profiles', {
        'select': 'name,personal_number,is_online,status',
        'personal_number': 'eq.$result',
        'limit': '1',
      });
      if (r.isNotEmpty) found = Map.from(r[0] as Map);
    } catch (e) {
      _snack('تعذر الاتصال بالخادم، تحقق من الانترنت وحاول مرة اخرى\n$e',
          seconds: 8);
      return;
    }

    if (found == null) {
      _snack('هذا الرقم غير مسجل بالتطبيق بعد');
      return;
    }
    if (!mounted) return;

    final name = (found['name'] ?? 'صديق').toString();
    final confirm = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تم العثور عليه'),
        content: Text('الاسم: $name\nالرقم الشخصي: $result'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إضافة صديق'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    // اضافة متبادلة: انت تضيفه وهو يضيفك تلقائيا ليتمكن من مراسلتك
    try {
      await ApiClient.insertRow('contacts', {
        'owner_number': LocalStore.personalNumber,
        'friend_number': result,
      });
    } catch (_) {}
    try {
      await ApiClient.insertRow('contacts', {
        'owner_number': result,
        'friend_number': LocalStore.personalNumber,
      });
    } catch (_) {}
    await _load();
    _snack('تمت إضافة $name كصديق');
  }

  Future<void> _createGroup() async {
    if (_contacts.isEmpty) {
      _snack('اضف اصدقاء اولا حتى تتمكن من انشاء مجموعة');
      return;
    }
    final nameCtrl = TextEditingController();
    final picked = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) => AlertDialog(
          title: const Text('مجموعة جديدة'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(
                    hintText: 'اسم المجموعة',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'اختر الاعضاء',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: _contacts.map<Widget>((f) {
                      final n = (f['friend_number'] ?? '').toString();
                      final nm = (f['name'] ?? 'صديق').toString();
                      return CheckboxListTile(
                        dense: true,
                        value: picked.contains(n),
                        title: Text(nm),
                        subtitle: Text(n, textDirection: TextDirection.ltr),
                        onChanged: (v) {
                          setD(() {
                            if (v == true) {
                              picked.add(n);
                            } else {
                              picked.remove(n);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('إنشاء'),
            ),
          ],
        ),
      ),
    );
    final gname = nameCtrl.text.trim();
    nameCtrl.dispose();
    if (ok != true) return;
    if (gname.isEmpty) {
      _snack('اكتب اسم المجموعة');
      return;
    }
    if (picked.isEmpty) {
      _snack('اختر عضوا واحدا على الاقل');
      return;
    }
    final me = LocalStore.personalNumber;
    try {
      final rows = await ApiClient.insertReturning('groups', {
        'name': gname,
        'creator_number': me,
      });
      final gid = int.parse('${(rows.first as Map)['id']}');
      await ApiClient.insertReturning('group_members', [
        {'group_id': gid, 'member_number': me},
        for (final n in picked) {'group_id': gid, 'member_number': n},
      ]);
      await GroupSeen.set(gid, 0);
      await _load();
      _tab.animateTo(1);
      _snack('تم انشاء المجموعة $gname');
    } catch (e) {
      _snack(
        'تعذر انشاء المجموعة، تاكد من تشغيل كود SQL الخاص بالمجموعات\n$e',
        seconds: 8,
      );
    }
  }

  Widget _presenceDot(bool online) => Container(
        width: 14,
        height: 14,
        decoration: BoxDecoration(
          color: online ? Colors.green : Colors.red,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
        ),
      );

  Widget _emptyNote(String t) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Text(
            t,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.black54, fontSize: 15),
          ),
        ),
      );

  Widget _friendsList() {
    if (_contacts.isEmpty) {
      return _emptyNote('لا يوجد أصدقاء بعد - اضغط + وأضف صديقك برقمه الشخصي');
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 90),
      itemCount: _contacts.length,
      itemBuilder: (c, i) {
        final f = _contacts[i];
        final name = (f['name'] ?? 'صديق').toString();
        final num =
            (f['friend_number'] ?? f['personal_number'] ?? '').toString();
        final online = f['is_online'] == true;
        final unread = (f['unread'] ?? 0) as int;
        return GoldCard(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: Stack(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: const BoxDecoration(
                    gradient: kGoldGradient,
                    shape: BoxShape.circle,
                  ),
                  child: UserAvatar(photo: (f['photo'] ?? '').toString()),
                ),
                Positioned(bottom: 0, left: 0, child: _presenceDot(online)),
              ],
            ),
            title: Text(
              name,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: kNight,
              ),
            ),
            subtitle: Row(
              children: [
                Text(num, textDirection: TextDirection.ltr),
                const SizedBox(width: 8),
                Text(
                  online ? 'متصل' : 'غير متصل',
                  style: TextStyle(
                    fontSize: 12,
                    color: online ? Colors.green : Colors.red,
                  ),
                ),
              ],
            ),
            trailing: _unreadBadge(unread),
            onTap: () async {
              _inChat = true;
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Screen5Chat(
                    friendName: name,
                    friendNumber: num,
                    isOnline: online,
                    friendPhoto: (f['photo'] ?? '').toString(),
                  ),
                ),
              );
              _inChat = false;
              _load(silent: true);
            },
          ),
        );
      },
    );
  }

  Widget _unreadBadge(int unread) {
    if (unread > 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.red,
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x55FF0000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          '$unread',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
          ),
        ),
      );
    }
    return const Icon(Icons.chat_bubble_outline, color: kRoyal);
  }

  Widget _settingsMenu() => PopupMenuButton<int>(
        tooltip: 'الاعدادات',
        icon: const Icon(Icons.settings, color: kGold, size: 22),
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: kGold.withOpacity(0.6)),
        ),
        onSelected: (v) async {
          if (v == 1) {
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const Screen3Profile(edit: true),
              ),
            );
            if (mounted) setState(() {});
            _load(silent: true);
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotesScreen()),
            );
          }
        },
        itemBuilder: (c) => const [
          PopupMenuItem<int>(
            value: 1,
            child: Row(
              children: [
                Icon(Icons.person, color: kRoyal, size: 20),
                SizedBox(width: 10),
                Text('تعديل الملف الشخصي'),
              ],
            ),
          ),
          PopupMenuItem<int>(
            value: 2,
            child: Row(
              children: [
                Icon(Icons.edit_note, color: kRoyal, size: 22),
                SizedBox(width: 10),
                Text('ملاحظات'),
              ],
            ),
          ),
        ],
      );

  Widget _groupsList() {
    if (_groups.isEmpty) {
      return _emptyNote('لا توجد مجموعات - اضغط + لانشاء مجموعة');
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 90),
      itemCount: _groups.length,
      itemBuilder: (c, i) {
        final g = _groups[i];
        final name = (g['name'] ?? 'مجموعة').toString();
        final gid = g['id'] as int;
        final unread = (g['unread'] ?? 0) as int;
        return GoldCard(
          margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          padding: EdgeInsets.zero,
          child: ListTile(
            leading: Container(
              padding: const EdgeInsets.all(2),
              decoration: const BoxDecoration(
                gradient: kGoldGradient,
                shape: BoxShape.circle,
              ),
              child: const CircleAvatar(
                backgroundColor: kTurquoise,
                child: Icon(Icons.groups, color: Colors.white),
              ),
            ),
            title: Text(
              name,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: kNight,
              ),
            ),
            subtitle: const Text('مجموعة'),
            trailing: _unreadBadge(unread),
            onTap: () async {
              _inChat = true;
              await Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Screen5Chat(
                    friendName: name,
                    groupId: gid,
                  ),
                ),
              );
              _inChat = false;
              _load(silent: true);
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final onFriends = _tab.index == 0;
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(
        title: const Text(
          'شلونكم چات',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 21,
            letterSpacing: 0.5,
          ),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
          _settingsMenu(),
        ],
        bottom: TabBar(
          controller: _tab,
          indicatorColor: kGoldLight,
          indicatorWeight: 3,
          labelColor: kGoldLight,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          tabs: const [
            Tab(text: 'الأصدقاء'),
            Tab(text: 'المجموعات'),
            Tab(text: 'العاب'),
          ],
        ),
      ),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          const IshtarWatermark(),
          _loading
              ? const Center(child: CircularProgressIndicator(color: kRoyal))
              : TabBarView(
                  controller: _tab,
                  children: [_friendsList(), _groupsList(), const GamesTab()],
                ),
        ],
      ),
      floatingActionButton: _tab.index == 2
          ? null
          : FloatingActionButton.extended(
        onPressed: onFriends ? _addFriend : _createGroup,
        backgroundColor: kGold,
        foregroundColor: kNight,
        icon: Icon(onFriends ? Icons.person_add : Icons.group_add),
        label: Text(
          onFriends ? 'إضافة صديق' : 'مجموعة جديدة',
          style: const TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

// ===================== شاشة المحادثة (فردية او مجموعة) =====================

// ===================== المرفقات (مستندات / صوت / فيديو) =====================
String fmtSize(int b) {
  if (b < 1024) return '$b B';
  if (b < 1024 * 1024) return '${(b / 1024).toStringAsFixed(0)} KB';
  return '${(b / 1024 / 1024).toStringAsFixed(1)} MB';
}

String fmtDur(Duration d) {
  final m = d.inMinutes;
  final sec = d.inSeconds % 60;
  return '$m:${sec.toString().padLeft(2, '0')}';
}

IconData fileIconFor(String name, String type) {
  if (type == 'audio') return Icons.audiotrack;
  if (type == 'video') return Icons.videocam;
  final ext = name.contains('.') ? name.split('.').last.toLowerCase() : '';
  switch (ext) {
    case 'pdf':
      return Icons.picture_as_pdf;
    case 'doc':
    case 'docx':
    case 'txt':
      return Icons.description;
    case 'xls':
    case 'xlsx':
    case 'csv':
      return Icons.table_chart;
    case 'zip':
    case 'rar':
      return Icons.folder_zip;
    default:
      return Icons.insert_drive_file;
  }
}

class AttachmentBubble extends StatefulWidget {
  final Map m;
  final String type;
  final bool isMine;
  const AttachmentBubble({
    super.key,
    required this.m,
    required this.type,
    required this.isMine,
  });

  @override
  State<AttachmentBubble> createState() => _AttachmentBubbleState();
}

class _AttachmentBubbleState extends State<AttachmentBubble> {
  AudioPlayer? _p;
  bool _playing = false;
  bool _loading = false;
  Duration _pos = Duration.zero;
  Duration _dur = Duration.zero;

  String get _remote => (widget.m['image_path'] ?? '').toString();
  String get _name {
    final parts = (widget.m['content'] ?? '').toString().split('||');
    return parts.isEmpty || parts[0].isEmpty ? 'ملف' : parts[0];
  }

  int get _size {
    final parts = (widget.m['content'] ?? '').toString().split('||');
    return parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
  }

  @override
  void dispose() {
    _p?.dispose();
    super.dispose();
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _openExternal() async {
    if (_remote.isEmpty) return;
    setState(() => _loading = true);
    try {
      final url = await ApiClient.resolveFileUrl(_remote);
      final ok = await launchUrl(
        Uri.parse(url),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) _snack('لا يوجد تطبيق يفتح هذا الملف');
    } catch (e) {
      _snack('تعذر فتح الملف');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggleAudio() async {
    if (_remote.isEmpty) return;
    try {
      if (_p == null) {
        setState(() => _loading = true);
        final url = await ApiClient.resolveFileUrl(_remote);
        final p = AudioPlayer();
        _p = p;
        p.onPlayerStateChanged.listen((st) {
          if (mounted) setState(() => _playing = st == PlayerState.playing);
        });
        p.onPositionChanged.listen((d) {
          if (mounted) setState(() => _pos = d);
        });
        p.onDurationChanged.listen((d) {
          if (mounted) setState(() => _dur = d);
        });
        p.onPlayerComplete.listen((_) {
          if (mounted) setState(() => _pos = Duration.zero);
        });
        await p.play(UrlSource(url));
        if (mounted) setState(() => _loading = false);
      } else if (_playing) {
        await _p!.pause();
      } else {
        await _p!.resume();
      }
    } catch (e) {
      if (mounted) setState(() => _loading = false);
      _snack('تعذر تشغيل الملف الصوتي');
    }
  }

  @override
  Widget build(BuildContext context) {
    final fg = widget.isMine ? Colors.white : kRoyal;
    final sub = widget.isMine ? Colors.white70 : Colors.black54;
    final uploading = _remote.isEmpty;
    final busy = uploading || _loading;
    final isAudio = widget.type == 'audio';

    final lead = Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        gradient: kGoldGradient,
        shape: BoxShape.circle,
        boxShadow: const [
          BoxShadow(color: Color(0x33000000), blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: busy
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: Colors.white,
              ),
            )
          : Icon(
              isAudio
                  ? (_playing ? Icons.pause : Icons.play_arrow)
                  : fileIconFor(_name, widget.type),
              color: Colors.white,
              size: 26,
            ),
    );

    final Widget info;
    if (isAudio) {
      final prog = _dur.inMilliseconds > 0
          ? (_pos.inMilliseconds / _dur.inMilliseconds).clamp(0.0, 1.0)
          : 0.0;
      info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: prog,
            minHeight: 4,
            backgroundColor: sub.withOpacity(0.3),
            color: kGold,
          ),
          const SizedBox(height: 4),
          Text(
            uploading
                ? 'جاري الرفع...'
                : '${fmtDur(_pos)} / ${_dur == Duration.zero ? fmtSize(_size) : fmtDur(_dur)}',
            style: TextStyle(color: sub, fontSize: 11),
          ),
        ],
      );
    } else {
      info = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: fg, fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            uploading
                ? 'جاري الرفع...'
                : '${widget.type == 'video' ? 'فيديو' : 'مستند'} - ${fmtSize(_size)} - اضغط للفتح',
            style: TextStyle(color: sub, fontSize: 11),
          ),
        ],
      );
    }

    return GestureDetector(
      onTap: uploading ? null : (isAudio ? _toggleAudio : _openExternal),
      child: SizedBox(
        width: 230,
        child: Row(
          children: [
            lead,
            const SizedBox(width: 10),
            Expanded(child: info),
          ],
        ),
      ),
    );
  }
}

// ===================== شاشة الملاحظات =====================
class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  final _ctrl = TextEditingController();
  double _size = 18;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _ctrl.text = p.getString('notes_text') ?? '';
    _size = p.getDouble('notes_font') ?? 18;
    if (mounted) setState(() {});
  }

  Future<void> _saveText() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('notes_text', _ctrl.text);
  }

  Future<void> _setSize(double v) async {
    final s = v.clamp(12.0, 40.0).toDouble();
    setState(() => _size = s);
    final p = await SharedPreferences.getInstance();
    await p.setDouble('notes_font', s);
  }

  @override
  void dispose() {
    final t = _ctrl.text;
    SharedPreferences.getInstance().then((p) => p.setString('notes_text', t));
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(
        title: const Text(
          'ملاحظات',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: kGold.withOpacity(0.7)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.text_decrease, color: kRoyal),
                        onPressed: () => _setSize(_size - 2),
                      ),
                      Expanded(
                        child: Slider(
                          min: 12,
                          max: 40,
                          divisions: 14,
                          value: _size,
                          activeColor: kRoyal,
                          thumbColor: kGold,
                          onChanged: _setSize,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.text_increase, color: kRoyal),
                        onPressed: () => _setSize(_size + 2),
                      ),
                      SizedBox(
                        width: 28,
                        child: Text(
                          '${_size.round()}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: kRoyal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: kGold, width: 1.2),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x1F1B3A8F),
                          blurRadius: 8,
                          offset: Offset(0, 3),
                        ),
                      ],
                    ),
                    child: TextField(
                      controller: _ctrl,
                      expands: true,
                      maxLines: null,
                      minLines: null,
                      textAlignVertical: TextAlignVertical.top,
                      style: TextStyle(fontSize: _size, height: 1.5),
                      decoration: const InputDecoration(
                        border: InputBorder.none,
                        hintText: 'اكتب ملاحظاتك هنا...',
                      ),
                      onChanged: (_) => _saveText(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class Screen5Chat extends StatefulWidget {
  final String friendName;
  final String friendNumber;
  final bool isOnline;
  final int? groupId;
  final String friendPhoto;

  const Screen5Chat({
    super.key,
    required this.friendName,
    this.friendNumber = '',
    this.isOnline = false,
    this.groupId,
    this.friendPhoto = '',
  });

  @override
  State<Screen5Chat> createState() => _Screen5ChatState();
}

class _Screen5ChatState extends State<Screen5Chat> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  List _msgs = [];
  final List _pending = [];
  final Map<String, String> _names = {};
  bool _showPanel = false;
  bool _busy = false;
  bool _online = false;
  int _prevIncoming = -1;
  int _namesTried = 0;
  Timer? _timer;

  bool get _isGroup => widget.groupId != null;

  @override
  void initState() {
    super.initState();
    _online = widget.isOnline;
    if (_isGroup) _loadNames();
    _load();
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _snack(String t, {int seconds = 3}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), duration: Duration(seconds: seconds)),
    );
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _loadNames() async {
    _namesTried++;
    try {
      final mem = await ApiClient.getRows('group_members', {
        'select': 'member_number',
        'group_id': 'eq.${widget.groupId}',
      });
      final nums = mem
          .map((e) => (e['member_number'] ?? '').toString())
          .where((s) => s.isNotEmpty)
          .toList();
      if (nums.isEmpty) return;
      final profs = await ApiClient.getRows('profiles', {
        'select': 'name,personal_number',
        'personal_number': 'in.(${nums.join(',')})',
      });
      for (final n in nums) {
        _names[n] = n;
      }
      for (final p in profs) {
        _names[(p['personal_number'] ?? '').toString()] =
            (p['name'] ?? '').toString();
      }
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _markRead() async {
    try {
      await ApiClient.updateRows(
        'messages',
        {
          'sender_number': 'eq.${widget.friendNumber}',
          'receiver_number': 'eq.${LocalStore.personalNumber}',
          'is_read': 'eq.false',
        },
        {'is_read': true},
      );
    } catch (_) {}
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    final me = LocalStore.personalNumber;
    final peer = widget.friendNumber;
    try {
      final List res;
      if (_isGroup) {
        res = await ApiClient.getRows('messages', {
          'select': '*',
          'group_id': 'eq.${widget.groupId}',
          'order': 'created_at.asc',
        });
      } else {
        res = await ApiClient.getRows('messages', {
          'select': '*',
          'or':
              '(and(sender_number.eq.$me,receiver_number.eq.$peer),and(sender_number.eq.$peer,receiver_number.eq.$me))',
          'order': 'created_at.asc',
        });
        // حالة الصديق (متصل / غير متصل)
        try {
          final p = await ApiClient.getRows('profiles', {
            'select': 'is_online,last_seen',
            'personal_number': 'eq.$peer',
            'limit': '1',
          });
          if (p.isNotEmpty) _online = presenceOnline(p[0] as Map);
        } catch (_) {}
      }

      // الرسائل التي حذفتها انت (عندك فقط) لا تظهر لك
      final vis = res
          .where((m) =>
              !(m['sender_number'] == me && m['hidden_for_sender'] == true))
          .toList();

      final incoming = vis.where((m) => m['sender_number'] != me).length;
      final hasNew = _prevIncoming >= 0 && incoming > _prevIncoming;
      final changed = vis.length != _msgs.length;
      _prevIncoming = incoming;
      _msgs = vis;

      if (_isGroup) {
        int maxId = 0;
        for (final m in res) {
          final id = int.tryParse('${m['id']}') ?? 0;
          if (id > maxId) maxId = id;
        }
        await GroupSeen.set(widget.groupId!, maxId);
        if (_namesTried < 3 &&
            vis.any((m) => !_names.containsKey('${m['sender_number']}'))) {
          _loadNames();
        }
      } else {
        final hasUnread = res.any(
          (m) => m['sender_number'] == peer && m['is_read'] != true,
        );
        if (hasUnread) _markRead();
      }

      if (hasNew) Alerts.ping();
      if (mounted) {
        setState(() {});
        if (changed) _scrollToEnd();
      }
    } catch (_) {}
    _busy = false;
  }

  Map<String, dynamic> _base(String type, String content) => {
        'sender_number': LocalStore.personalNumber,
        if (_isGroup)
          'group_id': widget.groupId
        else
          'receiver_number': widget.friendNumber,
        'content': content,
        'message_type': type,
        'is_read': false,
      };

  Future<void> _send(String type, String content) async {
    final msg = _base(type, content);
    setState(() {
      _showPanel = false;
      _pending.add(msg);
    });
    _scrollToEnd();
    try {
      await ApiClient.insertRow('messages', msg);
    } catch (e) {
      _snack('تعذر ارسال الرسالة\n$e', seconds: 6);
    }
    _pending.remove(msg);
    _busy = false;
    await _load();
  }

  Future<void> _sendText(String text) async {
    final t = text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    await _send('text', t);
  }

  void _insertEmoji(String e) {
    final t = _ctrl.text + e;
    _ctrl.value = TextEditingValue(
      text: t,
      selection: TextSelection.collapsed(offset: t.length),
    );
  }

  Future<void> _sendImage() async {
    final picker = ImagePicker();
    final f = await picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 60,
      maxWidth: 1280,
    );
    if (f == null) return;
    final msg = {
      ..._base('image', '[صورة]'),
      'local_path': f.path,
    };
    setState(() => _pending.add(msg));
    _scrollToEnd();
    try {
      final name = await ApiClient.uploadImage(File(f.path));
      final toSend = _base('image', '[صورة]');
      toSend['image_path'] = name;
      await ApiClient.insertRow('messages', toSend);
    } catch (e) {
      _snack('تعذر ارسال الصورة\n$e', seconds: 8);
    }
    _pending.remove(msg);
    _busy = false;
    await _load();
  }

  void _attachMenu() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            _attachTile(c, Icons.insert_drive_file, 'مستند او ملف', 'file'),
            _attachTile(c, Icons.audiotrack, 'ملف صوتي', 'audio'),
            _attachTile(c, Icons.videocam, 'فيديو', 'video'),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _attachTile(BuildContext c, IconData icon, String label, String kind) =>
      ListTile(
        leading: CircleAvatar(
          backgroundColor: kRoyal,
          child: Icon(icon, color: kGold),
        ),
        title: Text(label),
        onTap: () {
          Navigator.pop(c);
          _sendPicked(kind);
        },
      );

  Future<void> _sendPicked(String kind) async {
    FilePickerResult? r;
    try {
      if (kind == 'audio') {
        r = await FilePicker.platform.pickFiles(type: FileType.audio);
      } else if (kind == 'video') {
        r = await FilePicker.platform.pickFiles(type: FileType.video);
      } else {
        r = await FilePicker.platform.pickFiles(type: FileType.any);
      }
    } catch (e) {
      _snack('تعذر فتح مختار الملفات\n$e', seconds: 6);
      return;
    }
    if (r == null || r.files.isEmpty) return;
    final f = r.files.first;
    final path = f.path;
    if (path == null) {
      _snack('تعذر قراءة الملف');
      return;
    }
    if (f.size > ApiClient.maxFileBytes) {
      _snack('حجم الملف ${fmtSize(f.size)} اكبر من الحد المسموح (50 ميغابايت)',
          seconds: 5);
      return;
    }
    final content = '${f.name}||${f.size}';
    final msg = {
      ..._base(kind, content),
      'local_path': path,
    };
    setState(() {
      _showPanel = false;
      _pending.add(msg);
    });
    _scrollToEnd();
    try {
      final stored = await ApiClient.uploadFile(File(path), f.name);
      final toSend = _base(kind, content);
      toSend['image_path'] = stored;
      await ApiClient.insertRow('messages', toSend);
    } catch (e) {
      _snack('تعذر ارسال الملف\n$e', seconds: 8);
    }
    _pending.remove(msg);
    _busy = false;
    await _load();
  }

  // حذف الرسالة من جهة المرسل فقط
  Future<void> _deleteMine(Map m) async {
    final id = m['id'];
    if (id == null) return;
    try {
      await ApiClient.updateRows(
        'messages',
        {'id': 'eq.$id'},
        {'hidden_for_sender': true},
      );
      if (mounted) setState(() => _msgs.removeWhere((x) => x['id'] == id));
    } catch (e) {
      _snack('تعذر حذف الرسالة. تاكد من تشغيل كود SQL الجديد\n$e', seconds: 6);
    }
  }

  void _msgMenu(Map m) {
    final isText = (m['message_type'] ?? 'text') == 'text';
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isText)
              ListTile(
                leading: const Icon(Icons.copy),
                title: const Text('نسخ'),
                onTap: () {
                  Clipboard.setData(
                    ClipboardData(text: (m['content'] ?? '').toString()),
                  );
                  Navigator.pop(c);
                },
              ),
            ListTile(
              leading: const Icon(Icons.delete, color: Colors.red),
              title: const Text('حذف عندي'),
              subtitle: Text(
                _isGroup
                    ? 'تبقى الرسالة ظاهرة عند باقي الاعضاء'
                    : 'تبقى الرسالة ظاهرة عند الطرف الاخر',
              ),
              onTap: () {
                Navigator.pop(c);
                _deleteMine(m);
              },
            ),
          ],
        ),
      ),
    );
  }

  void _showMembers() {
    showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('الاعضاء'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: _names.entries
                .map(
                  (e) => ListTile(
                    dense: true,
                    leading: const Icon(Icons.person),
                    title: Text(e.value),
                    subtitle: Text(e.key, textDirection: TextDirection.ltr),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('اغلاق'),
          ),
        ],
      ),
    );
  }

  Widget _imageOf(Map m, {double? w, double? h, BoxFit fit = BoxFit.cover}) {
    final local = (m['local_path'] ?? '').toString();
    final remote = (m['image_path'] ?? '').toString();
    if (local.isNotEmpty && File(local).existsSync()) {
      return Image.file(File(local), width: w, height: h, fit: fit);
    }
    if (remote.isNotEmpty && !remote.startsWith('/')) {
      return RemoteImage(name: remote, width: w, height: h, fit: fit);
    }
    if (remote.startsWith('/') && File(remote).existsSync()) {
      return Image.file(File(remote), width: w, height: h, fit: fit);
    }
    return Container(
      width: w ?? 180,
      height: h ?? 100,
      color: Colors.black12,
      child: const Center(
        child: Text('الصورة غير متاحة', style: TextStyle(fontSize: 12)),
      ),
    );
  }

  void _openImage(Map m) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            title: const Text('الصورة'),
            backgroundColor: kRoyal,
            foregroundColor: Colors.white,
          ),
          body: Center(
            child: InteractiveViewer(
              child: _imageOf(m, fit: BoxFit.contain),
            ),
          ),
        ),
      ),
    );
  }

  Widget _readIcon(Map m) {
    if (_isGroup) return const SizedBox();
    final isMine = m['sender_number'] == LocalStore.personalNumber;
    if (!isMine) return const SizedBox();
    final read = m['is_read'] == true;
    if (read) {
      return const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.done_all, size: 14, color: Colors.blue),
          SizedBox(width: 2),
          Text('تمت القراءة', style: TextStyle(fontSize: 10, color: Colors.blue)),
        ],
      );
    }
    return const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.done, size: 14, color: Colors.black45),
        SizedBox(width: 2),
        Text(
          'تم الإرسال',
          style: TextStyle(fontSize: 10, color: Colors.black45),
        ),
      ],
    );
  }

  Widget _bubbleBody(Map m, bool isMine) {
    final type = (m['message_type'] ?? 'text').toString();
    if (type == 'image') {
      return GestureDetector(
        onTap: () => _openImage(m),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: _imageOf(m, w: 180, h: 140),
        ),
      );
    }
    if (type == 'file' || type == 'audio' || type == 'video') {
      return AttachmentBubble(m: m, type: type, isMine: isMine);
    }
    final content = (m['content'] ?? '').toString();
    if (type == 'sticker') {
      final s = findSticker(content);
      if (s != null) {
        return SizedBox(width: 130, height: 110, child: stickerCard(s));
      }
    }
    return Text(
      content,
      style: TextStyle(color: isMine ? Colors.white : Colors.black87),
    );
  }

  PreferredSizeWidget _appBar() {
    if (_isGroup) {
      return iqAppBar(
        center: false,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.friendName,
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
            ),
            Text(
              _names.isEmpty ? 'مجموعة' : '${_names.length} عضو',
              style: const TextStyle(fontSize: 12, color: kGoldLight),
            ),
          ],
        ),
        actions: [
          IconButton(icon: const Icon(Icons.people), onPressed: _showMembers),
        ],
      );
    }
    return iqAppBar(
      center: false,
      title: Row(children: [
        Container(
          padding: const EdgeInsets.all(2),
          decoration: const BoxDecoration(
            gradient: kGoldGradient,
            shape: BoxShape.circle,
          ),
          child: UserAvatar(photo: widget.friendPhoto, radius: 17),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.friendName,
            style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
          ),
          Row(
            children: [
              Text(
                widget.friendNumber,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
                textDirection: TextDirection.ltr,
              ),
              const SizedBox(width: 6),
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: _online ? Colors.greenAccent : Colors.redAccent,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                _online ? 'متصل' : 'غير متصل',
                style: const TextStyle(fontSize: 12, color: Colors.white70),
              ),
            ],
          ),
        ],
      ),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final shown = [..._msgs, ..._pending];
    final maxW = MediaQuery.of(context).size.width * 0.78;
    OutlineInputBorder ob(Color c, double w) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(24),
          borderSide: BorderSide(color: c, width: w),
        );
    return Scaffold(
      backgroundColor: kBeige,
      appBar: _appBar(),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          const IshtarWatermark(),
          Column(
            children: [
              Expanded(
                child: shown.isEmpty
                    ? const Center(
                        child: Text('لا توجد رسائل بعد - ابدا المحادثة'),
                      )
                    : ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: shown.length,
                        itemBuilder: (c, i) {
                          final m = shown[i] as Map;
                          final isMine =
                              m['sender_number'] == LocalStore.personalNumber;
                          final sender = (m['sender_number'] ?? '').toString();
                          return Align(
                            alignment: isMine
                                ? Alignment.centerRight
                                : Alignment.centerLeft,
                            child: GestureDetector(
                              onLongPress: (isMine && m['id'] != null)
                                  ? () => _msgMenu(m)
                                  : null,
                              child: Container(
                                constraints: BoxConstraints(maxWidth: maxW),
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  gradient: isMine ? kMineGradient : null,
                                  color: isMine ? null : Colors.white,
                                  borderRadius: BorderRadius.only(
                                    topLeft: const Radius.circular(18),
                                    topRight: const Radius.circular(18),
                                    bottomLeft:
                                        Radius.circular(isMine ? 18 : 4),
                                    bottomRight:
                                        Radius.circular(isMine ? 4 : 18),
                                  ),
                                  border: isMine
                                      ? null
                                      : Border.all(
                                          color: kGold.withOpacity(0.45),
                                        ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x141B3A8F),
                                      blurRadius: 6,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (_isGroup && !isMine)
                                      Padding(
                                        padding:
                                            const EdgeInsets.only(bottom: 4),
                                        child: Text(
                                          _names[sender] ?? sender,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: kRoyal,
                                          ),
                                        ),
                                      ),
                                    _bubbleBody(m, isMine),
                                    const SizedBox(height: 4),
                                    _readIcon(m),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              if (_showPanel)
                StickerPanel(
                  onEmoji: _insertEmoji,
                  onSticker: (s) => _send('sticker', s.text),
                ),
              Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: kGold, width: 1.2)),
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(
                          Icons.emoji_emotions_outlined,
                          color: kRoyal,
                          size: 28,
                        ),
                        onPressed: () =>
                            setState(() => _showPanel = !_showPanel),
                      ),
                      IconButton(
                        icon: const Icon(Icons.image_outlined, color: kRoyal),
                        onPressed: _sendImage,
                      ),
                      IconButton(
                        icon: const Icon(Icons.attach_file, color: kRoyal),
                        onPressed: _attachMenu,
                      ),
                      Expanded(
                        child: TextField(
                          controller: _ctrl,
                          minLines: 1,
                          maxLines: 4,
                          decoration: InputDecoration(
                            hintText: 'اكتب رسالتك...',
                            filled: true,
                            fillColor: kBeige,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            border: ob(kGold, 1),
                            enabledBorder: ob(kGold.withOpacity(0.6), 1),
                            focusedBorder: ob(kRoyal, 1.6),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _sendText(_ctrl.text),
                        child: Container(
                          width: 46,
                          height: 46,
                          decoration: const BoxDecoration(
                            gradient: kHeaderGradient,
                            shape: BoxShape.circle,
                            border: Border.fromBorderSide(
                              BorderSide(color: kGold, width: 1.5),
                            ),
                          ),
                          child: const Icon(
                            Icons.send,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ===================== الالعاب (3D عالية الجرافيك) =====================
final Random _gRng = Random();

class GameStore {
  static Future<int> getInt(String key) async {
    final p = await SharedPreferences.getInstance();
    return p.getInt(key) ?? 0;
  }

  static Future<void> setInt(String key, int v) async {
    final p = await SharedPreferences.getInstance();
    await p.setInt(key, v);
  }
}

class GamesTab extends StatelessWidget {
  const GamesTab({super.key});

  Widget _card(
    BuildContext context, {
    required String badge,
    required String emoji,
    required String title,
    required String sub,
    required List<Color> colors,
    required Widget screen,
  }) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: kGoldGradient,
        boxShadow: const [
          BoxShadow(
            color: Color(0x330A1B52),
            blurRadius: 14,
            offset: Offset(0, 7),
          ),
        ],
      ),
      padding: const EdgeInsets.all(1.8),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.white, Color(0xFFF6F2E6)],
          ),
          borderRadius: BorderRadius.circular(20.5),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(20.5),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => screen),
            ),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Align(
                    alignment: Alignment.topRight,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: colors.first.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: colors.first.withOpacity(0.35),
                        ),
                      ),
                      child: Text(
                        badge,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: colors.first,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        center: const Alignment(-0.32, -0.35),
                        radius: 0.92,
                        colors: [
                          Color.lerp(colors.last, Colors.white, 0.35)!,
                          colors.last,
                          colors.first,
                        ],
                      ),
                      border: Border.all(color: kGoldLight, width: 2.2),
                      boxShadow: [
                        BoxShadow(
                          color: colors.first.withOpacity(0.42),
                          blurRadius: 12,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(emoji, style: const TextStyle(fontSize: 34)),
                  ),
                  Column(
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.bold,
                          color: kNight,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: Colors.black54,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GridView.count(
      padding: const EdgeInsets.all(16),
      crossAxisCount: 2,
      mainAxisSpacing: 16,
      crossAxisSpacing: 16,
      childAspectRatio: 0.88,
      children: [
        _card(
          context,
          badge: 'تحدي 3D',
          emoji: '🧠',
          title: 'بنك المعلومات',
          sub: '10 أسئلة ووقت محدود',
          colors: const [kNight, kRoyal],
          screen: const TriviaScreen(),
        ),
        _card(
          context,
          badge: 'ذكاء 3D',
          emoji: '⚔️',
          title: 'X - O',
          sub: 'ضد الحاسوب',
          colors: const [Color(0xFF006B68), kTurquoise],
          screen: const TicTacToeScreen(),
        ),
        _card(
          context,
          badge: 'ألغاز 3D',
          emoji: '🧪',
          title: 'فرز المياه',
          sub: 'مراحل متدرجة',
          colors: const [Color(0xFF0D47A1), Color(0xFF26C6DA)],
          screen: const WaterSortScreen(),
        ),
        _card(
          context,
          badge: 'تراثي 3D',
          emoji: '💍',
          title: 'محيبس',
          sub: 'خمّن واخفِ الخاتم',
          colors: const [kGoldDeep, kGold],
          screen: const MehibesScreen(),
        ),
      ],
    );
  }
}

Widget gameChip(String text, {Color color = kRoyal}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, color.withOpacity(0.12)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.55), width: 1.3),
        boxShadow: const [
          BoxShadow(
            color: Color(0x180A1B52),
            blurRadius: 6,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Text(
        text,
        style: TextStyle(
          fontWeight: FontWeight.bold,
          color: color,
          fontSize: 13.5,
        ),
      ),
    );

class Orb3D extends StatelessWidget {
  final String emoji;
  final Color c1;
  final Color c2;
  final double size;
  const Orb3D({
    super.key,
    required this.emoji,
    this.c1 = kNight,
    this.c2 = kRoyal,
    this.size = 84,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          center: const Alignment(-0.32, -0.35),
          radius: 0.92,
          colors: [
            Color.lerp(c2, Colors.white, 0.35)!,
            c2,
            c1,
          ],
        ),
        border: Border.all(color: kGoldLight, width: 2.4),
        boxShadow: [
          BoxShadow(
            color: c1.withOpacity(0.45),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(emoji, style: TextStyle(fontSize: size * 0.48)),
    );
  }
}

// ---------------------- الرسامات ثلاثية الأبعاد ----------------------

class Piece3DPainter extends CustomPainter {
  final String mark; // 'X' أو 'O'
  final bool highlight;
  final double pop;

  Piece3DPainter({
    required this.mark,
    this.highlight = false,
    this.pop = 1.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (mark.isEmpty) return;
    final s = size.shortestSide;
    final cx = size.width / 2;
    final cy = size.height / 2;
    final scale = 0.72 + 0.28 * pop;

    canvas.save();
    canvas.translate(cx, cy);
    canvas.scale(scale);
    canvas.translate(-cx, -cy);

    final shadowPaint = Paint()
      ..color = const Color(0x3A0A1B52)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8);

    final baseColor = mark == 'X' ? kRoyal : kTurquoise;
    final lightColor =
        mark == 'X' ? const Color(0xFF5A88F5) : const Color(0xFF5BF5DE);
    final darkColor = mark == 'X' ? kNight : const Color(0xFF006B68);

    if (mark == 'X') {
      final stroke = s * 0.16;
      final pad = s * 0.23;

      canvas.save();
      canvas.translate(0, s * 0.068);
      final sh = Paint()
        ..color = shadowPaint.color
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..maskFilter = shadowPaint.maskFilter;
      canvas.drawLine(Offset(pad, pad), Offset(s - pad, s - pad), sh);
      canvas.drawLine(Offset(s - pad, pad), Offset(pad, s - pad), sh);
      canvas.restore();

      canvas.save();
      canvas.translate(0, s * 0.036);
      final depth = Paint()
        ..color = darkColor
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(pad, pad), Offset(s - pad, s - pad), depth);
      canvas.drawLine(Offset(s - pad, pad), Offset(pad, s - pad), depth);
      canvas.restore();

      final rect = Offset.zero & size;
      final face = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [lightColor, baseColor],
        ).createShader(rect)
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(Offset(pad, pad), Offset(s - pad, s - pad), face);
      canvas.drawLine(Offset(s - pad, pad), Offset(pad, s - pad), face);

      final spec = Paint()
        ..color = Colors.white.withOpacity(0.58)
        ..strokeWidth = stroke * 0.24
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(pad + 2, pad - 1),
        Offset(s - pad - 4, s - pad - 5),
        spec,
      );
    } else {
      final radius = s * 0.29;
      final stroke = s * 0.15;
      final center = Offset(cx, cy);

      canvas.drawCircle(
        center.translate(0, s * 0.068),
        radius,
        Paint()
          ..color = shadowPaint.color
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..maskFilter = shadowPaint.maskFilter,
      );

      canvas.drawCircle(
        center.translate(0, s * 0.036),
        radius,
        Paint()
          ..color = darkColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );

      final rect = Rect.fromCircle(center: center, radius: radius);
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..shader = SweepGradient(
            colors: [lightColor, baseColor, darkColor, lightColor],
          ).createShader(rect)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );

      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius - stroke * 0.15),
        -2.5,
        1.1,
        false,
        Paint()
          ..color = Colors.white.withOpacity(0.68)
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke * 0.25
          ..strokeCap = StrokeCap.round,
      );
    }

    if (highlight) {
      canvas.drawCircle(
        Offset(cx, cy),
        s * 0.43,
        Paint()
          ..color = kGold.withOpacity(0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3.5,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant Piece3DPainter old) =>
      old.mark != mark || old.highlight != highlight || old.pop != pop;
}

class Piece3DWidget extends StatefulWidget {
  final String mark;
  final bool highlight;
  const Piece3DWidget({
    super.key,
    required this.mark,
    this.highlight = false,
  });

  @override
  State<Piece3DWidget> createState() => _Piece3DWidgetState();
}

class _Piece3DWidgetState extends State<Piece3DWidget>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  )..forward();

  @override
  void didUpdateWidget(covariant Piece3DWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mark != widget.mark && widget.mark.isNotEmpty) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => CustomPaint(
        painter: Piece3DPainter(
          mark: widget.mark,
          highlight: widget.highlight,
          pop: Curves.easeOutBack.transform(_c.value.clamp(0.0, 1.0)),
        ),
      ),
    );
  }
}

class Tube3DPainter extends CustomPainter {
  final List<int> layers;
  final List<Color> palette;
  final bool selected;

  Tube3DPainter({
    required this.layers,
    required this.palette,
    required this.selected,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.5, h - 2),
        width: w * 0.9,
        height: 11,
      ),
      Paint()
        ..color = const Color(0x380A1B52)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
    );

    final tubeRect = RRect.fromRectAndCorners(
      Rect.fromLTWH(4, 8, w - 8, h - 14),
      topLeft: const Radius.circular(9),
      topRight: const Radius.circular(9),
      bottomLeft: Radius.circular(w * 0.42),
      bottomRight: Radius.circular(w * 0.42),
    );

    canvas.drawRRect(
      tubeRect,
      Paint()
        ..shader = LinearGradient(
          colors: [
            Colors.white.withOpacity(0.88),
            const Color(0xFFDCE7FF).withOpacity(0.45),
            Colors.white.withOpacity(0.78),
          ],
        ).createShader(tubeRect.outerRect),
    );

    const cap = 4;
    final usableH = h - 26;
    final slotH = usableH / cap;

    canvas.save();
    canvas.clipRRect(
      RRect.fromRectAndCorners(
        Rect.fromLTWH(7, 12, w - 14, h - 20),
        topLeft: const Radius.circular(6),
        topRight: const Radius.circular(6),
        bottomLeft: Radius.circular(w * 0.36),
        bottomRight: Radius.circular(w * 0.36),
      ),
    );

    for (int idx = 0; idx < layers.length; idx++) {
      final c = palette[layers[idx] % palette.length];
      final top = (h - 11) - (idx + 1) * slotH;
      final r = Rect.fromLTWH(6, top + 1, w - 12, slotH - 2);

      canvas.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            colors: [
              c.withOpacity(0.95),
              Colors.white.withOpacity(0.34),
              c,
            ],
            stops: const [0.0, 0.34, 1.0],
          ).createShader(r),
      );

      canvas.drawOval(
        Rect.fromLTWH(7, top - 2, w - 14, 7),
        Paint()..color = Colors.white.withOpacity(0.38),
      );
    }
    canvas.restore();

    // لمعة زجاجية عمودية
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.18, 14, w * 0.11, h - 30),
        const Radius.circular(8),
      ),
      Paint()..color = Colors.white.withOpacity(0.45),
    );

    // فوهة الأنبوب العلوية
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(2, 5, w - 4, 6),
        const Radius.circular(4),
      ),
      Paint()..color = selected ? kTurquoise : kGoldLight,
    );

    canvas.drawRRect(
      tubeRect,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 3.2 : 2.0
        ..color = selected ? kTurquoise : kGold,
    );
  }

  @override
  bool shouldRepaint(covariant Tube3DPainter old) =>
      old.selected != selected ||
      old.layers.length != layers.length ||
      old.layers.join(',') != layers.join(',');
}

class TimerRing3DPainter extends CustomPainter {
  final double progress;
  final Color color;
  TimerRing3DPainter({required this.progress, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.shortestSide * 0.42;

    canvas.drawCircle(
      c.translate(0, 3),
      r,
      Paint()
        ..color = const Color(0x280A1B52)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7,
    );

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..color = Colors.black12
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -pi / 2,
      2 * pi * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6.5
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant TimerRing3DPainter old) =>
      old.progress != progress || old.color != color;
}

// ---------------------- بنك المعلومات (3D) ----------------------
class TriviaQ {
  final String cat;
  final String q;
  final String correct;
  final List<String> options;
  TriviaQ(this.cat, this.q, this.correct, this.options);
}

// نسخة احتياطية صغيرة تعمل اذا تعذر قراءة الاسئلة من Supabase
// الترتيب: الفئة، السؤال، الجواب الصحيح، ثلاثة اجوبة خاطئة
const List<List<String>> kFallbackQs = [
  ['عراقيات', 'ما عاصمة العراق؟', 'بغداد', 'البصرة', 'الموصل', 'أربيل'],
  ['عراقيات', 'ما النهران الرئيسيان في العراق؟', 'دجلة والفرات', 'النيل والفرات', 'دجلة والنيل', 'الليطاني والفرات'],
  ['عراقيات', 'ما العملة الرسمية في العراق؟', 'الدينار', 'الريال', 'الدرهم', 'الليرة'],
  ['عراقيات', 'أي مدينة تشتهر ببوابة عشتار؟', 'بابل', 'أور', 'سامراء', 'الحضر'],
  ['عراقيات', 'من الشاعر العراقي صاحب «أنشودة المطر»؟', 'بدر شاكر السياب', 'نزار قباني', 'المتنبي', 'أحمد شوقي'],
  ['جغرافيا', 'ما أكبر قارات العالم؟', 'آسيا', 'إفريقيا', 'أوروبا', 'أمريكا الشمالية'],
  ['جغرافيا', 'ما عاصمة مصر؟', 'القاهرة', 'الإسكندرية', 'الجيزة', 'أسوان'],
  ['جغرافيا', 'ما عاصمة اليابان؟', 'طوكيو', 'بكين', 'سيول', 'أوساكا'],
  ['علوم', 'كم عدد كواكب المجموعة الشمسية؟', '8', '7', '9', '10'],
  ['علوم', 'ما الكوكب المعروف بالكوكب الأحمر؟', 'المريخ', 'الزهرة', 'المشتري', 'عطارد'],
  ['علوم', 'ما الرمز الكيميائي للماء؟', 'H2O', 'CO2', 'O2', 'NaCl'],
  ['رياضة', 'كم عدد لاعبي فريق كرة القدم داخل الملعب؟', '11', '9', '10', '12'],
  ['رياضة', 'في أي عام فاز العراق بكأس آسيا لكرة القدم؟', '2007', '2004', '2011', '2015'],
  ['ثقافة عامة', 'من رسم لوحة الموناليزا؟', 'ليوناردو دافنشي', 'بيكاسو', 'فان غوخ', 'ميكيلانجلو'],
  ['ثقافة عامة', 'كم عدد ألوان قوس قزح؟', '7', '5', '6', '8'],
];

class TriviaScreen extends StatefulWidget {
  const TriviaScreen({super.key});

  @override
  State<TriviaScreen> createState() => _TriviaScreenState();
}

class _TriviaScreenState extends State<TriviaScreen> {
  static const int _perQ = 15;
  static const int _count = 10;

  List<List<String>> _bank = [];
  bool _loading = true;
  bool _fromServer = false;
  String _cat = 'الكل';

  List<TriviaQ> _round = [];
  bool _started = false;
  bool _finished = false;
  int _i = 0;
  int _score = 0;
  int _right = 0;
  int _left = _perQ;
  int _best = 0;
  int? _picked;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _init();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _init() async {
    _best = await GameStore.getInt('trivia_best');
    final bank = <List<String>>[];
    try {
      final rows = await ApiClient.getRows('questions', {
        'select': 'category,question,correct,wrong1,wrong2,wrong3',
        'active': 'eq.true',
        'limit': '1000',
      });
      for (final r in rows) {
        final m = r as Map;
        final q = (m['question'] ?? '').toString().trim();
        final c = (m['correct'] ?? '').toString().trim();
        final w = [
          (m['wrong1'] ?? '').toString().trim(),
          (m['wrong2'] ?? '').toString().trim(),
          (m['wrong3'] ?? '').toString().trim(),
        ].where((e) => e.isNotEmpty).toList();
        if (q.isEmpty || c.isEmpty || w.length < 3) continue;
        bank.add([(m['category'] ?? 'عام').toString(), q, c, ...w]);
      }
    } catch (_) {}
    _fromServer = bank.length >= _count;
    if (!_fromServer) {
      bank
        ..clear()
        ..addAll(kFallbackQs);
    }
    if (!mounted) return;
    setState(() {
      _bank = bank;
      _loading = false;
    });
  }

  List<String> get _cats {
    final s = <String>{};
    for (final b in _bank) {
      s.add(b[0]);
    }
    return ['الكل', ...s];
  }

  void _start() {
    var pool = _cat == 'الكل'
        ? [..._bank]
        : _bank.where((b) => b[0] == _cat).toList();
    if (pool.length < _count) pool = [..._bank];
    pool.shuffle(_gRng);
    _round = pool.take(_count).map((b) {
      final opts = [b[2], b[3], b[4], b[5]]..shuffle(_gRng);
      return TriviaQ(b[0], b[1], b[2], opts);
    }).toList();
    setState(() {
      _started = true;
      _finished = false;
      _i = 0;
      _score = 0;
      _right = 0;
      _picked = null;
      _left = _perQ;
    });
    _runTimer();
  }

  void _runTimer() {
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _picked != null) return;
      if (_left <= 1) {
        setState(() => _left = 0);
        _answer(-1);
      } else {
        setState(() => _left--);
      }
    });
  }

  void _answer(int idx) {
    if (_picked != null) return;
    _timer?.cancel();
    final q = _round[_i];
    final ok = idx >= 0 && q.options[idx] == q.correct;
    setState(() {
      _picked = idx;
      if (ok) {
        _score += 10 + _left;
        _right++;
      }
    });
    Future.delayed(const Duration(milliseconds: 1400), _next);
  }

  Future<void> _next() async {
    if (!mounted) return;
    if (_i + 1 >= _round.length) {
      if (_score > _best) {
        _best = _score;
        await GameStore.setInt('trivia_best', _best);
      }
      if (!mounted) return;
      setState(() => _finished = true);
      return;
    }
    setState(() {
      _i++;
      _picked = null;
      _left = _perQ;
    });
    _runTimer();
  }

  Widget _menu() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        const SizedBox(height: 8),
        const Center(child: Orb3D(emoji: '🧠', c1: kNight, c2: kRoyal, size: 88)),
        const SizedBox(height: 12),
        const Center(
          child: Text(
            'بنك المعلومات',
            style: TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.bold,
              color: kNight,
            ),
          ),
        ),
        const SizedBox(height: 6),
        Center(
          child: Text(
            '10 أسئلة، لكل سؤال 15 ثانية، وكل ما أجبت أسرع زادت نقاطك',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.black.withOpacity(0.6)),
          ),
        ),
        const SizedBox(height: 14),
        Center(child: gameChip('أعلى نتيجة: $_best', color: kGoldDeep)),
        const SizedBox(height: 18),
        iqLabel('اختر الفئة'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _cats
              .map(
                (c) => ChoiceChip(
                  label: Text(c),
                  selected: _cat == c,
                  selectedColor: kGoldLight,
                  onSelected: (_) => setState(() => _cat = c),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 22),
        GradientButton(label: 'ابدأ اللعب', onPressed: _start),
        if (!_fromServer) ...[
          const SizedBox(height: 10),
          const Center(
            child: Text(
              'تعذر تحميل الأسئلة من الخادم، تم استخدام أسئلة قليلة محفوظة بالتطبيق',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: Colors.black45),
            ),
          ),
        ],
      ],
    );
  }

  Widget _quiz() {
    final q = _round[_i];
    final timerColor = _left <= 5 ? Colors.red : kTurquoise;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            gameChip('السؤال ${_i + 1} / ${_round.length}'),
            SizedBox(
              width: 56,
              height: 56,
              child: CustomPaint(
                painter: TimerRing3DPainter(
                  progress: _left / _perQ,
                  color: timerColor,
                ),
                child: Center(
                  child: Text(
                    '$_left',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                      color: timerColor,
                    ),
                  ),
                ),
              ),
            ),
            gameChip('النقاط: $_score', color: kGoldDeep),
          ],
        ),
        const SizedBox(height: 14),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 260),
          transitionBuilder: (child, anim) => ScaleTransition(
            scale: Tween<double>(begin: 0.96, end: 1.0).animate(anim),
            child: FadeTransition(opacity: anim, child: child),
          ),
          child: Container(
            key: ValueKey('q_$_i'),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: kGoldGradient,
              boxShadow: const [
                BoxShadow(
                  color: Color(0x360A1B52),
                  blurRadius: 14,
                  offset: Offset(0, 7),
                ),
              ],
            ),
            padding: const EdgeInsets.all(1.8),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.white, Color(0xFFF7F9FF)],
                ),
                borderRadius: BorderRadius.circular(18.5),
              ),
              child: Column(
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: kRoyal.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      q.cat,
                      style: const TextStyle(
                        color: kRoyal,
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    q.q,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: kNight,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        for (int k = 0; k < q.options.length; k++) _optionBtn(q, k),
      ],
    );
  }

  Widget _optionBtn(TriviaQ q, int k) {
    Color cTop = Colors.white;
    Color cBot = const Color(0xFFF3F6FF);
    Color border = kGold.withOpacity(0.7);
    if (_picked != null) {
      if (q.options[k] == q.correct) {
        cTop = const Color(0xFFE7FAEE);
        cBot = const Color(0xFFC8F0D7);
        border = Colors.green;
      } else if (k == _picked) {
        cTop = const Color(0xFFFFECEC);
        cBot = const Color(0xFFF9CACA);
        border = Colors.red;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [cTop, cBot],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 1.8),
          boxShadow: const [
            BoxShadow(
              color: Color(0x260A1B52),
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _picked == null ? () => _answer(k) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 14),
              child: Text(
                q.options[k],
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: kNight,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _result() {
    final isBest = _score >= _best && _score > 0;
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const SizedBox(height: 20),
        Center(
          child: Orb3D(
            emoji: _right >= 8 ? '🏆' : (_right >= 5 ? '👏' : '💪'),
            c1: kGoldDeep,
            c2: kGold,
            size: 94,
          ),
        ),
        const SizedBox(height: 14),
        Center(
          child: Text(
            'أجبت صح على $_right من ${_round.length}',
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: kNight,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(child: gameChip('نقاطك: $_score', color: kGoldDeep)),
        if (isBest)
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Center(
              child: Text(
                '🎉 هذي أعلى نتيجة وصلتلها!',
                style: TextStyle(fontWeight: FontWeight.bold, color: kTurquoise),
              ),
            ),
          ),
        const SizedBox(height: 26),
        GradientButton(label: 'العب مرة ثانية', onPressed: _start),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () => setState(() {
            _started = false;
            _finished = false;
          }),
          child: const Text('تغيير الفئة'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator(color: kRoyal));
    } else if (!_started) {
      body = _menu();
    } else if (_finished) {
      body = _result();
    } else {
      body = _quiz();
    }
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(title: const Text('بنك المعلومات')),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          body,
        ],
      ),
    );
  }
}

// ---------------------- X - O (3D) ----------------------
const List<List<int>> _kLines = [
  [0, 1, 2],
  [3, 4, 5],
  [6, 7, 8],
  [0, 3, 6],
  [1, 4, 7],
  [2, 5, 8],
  [0, 4, 8],
  [2, 4, 6],
];

class TicTacToeScreen extends StatefulWidget {
  const TicTacToeScreen({super.key});

  @override
  State<TicTacToeScreen> createState() => _TicTacToeScreenState();
}

class _TicTacToeScreenState extends State<TicTacToeScreen> {
  List<String> _b = List.filled(9, '');
  bool _hard = true;
  bool _locked = false;
  bool _compStarts = false;
  List<int> _win = [];
  String _msg = 'دورك، انت X';
  int _wins = 0;
  int _losses = 0;
  int _draws = 0;

  // يرجع X او O او draw او فارغ اذا مستمرة
  String _result(List<String> b) {
    for (final l in _kLines) {
      if (b[l[0]] != '' && b[l[0]] == b[l[1]] && b[l[1]] == b[l[2]]) {
        return b[l[0]];
      }
    }
    if (!b.contains('')) return 'draw';
    return '';
  }

  int _minimax(List<String> b, bool compTurn, int depth) {
    final r = _result(b);
    if (r == 'O') return 10 - depth;
    if (r == 'X') return depth - 10;
    if (r == 'draw') return 0;
    int best = compTurn ? -100 : 100;
    for (int i = 0; i < 9; i++) {
      if (b[i] != '') continue;
      b[i] = compTurn ? 'O' : 'X';
      final s = _minimax(b, !compTurn, depth + 1);
      b[i] = '';
      best = compTurn ? max(best, s) : min(best, s);
    }
    return best;
  }

  int _pickMove() {
    final empty = [for (int i = 0; i < 9; i++) if (_b[i] == '') i];
    if (!_hard) {
      // السهل: يسد الفوز احيانا فقط، والغالب عشوائي
      if (_gRng.nextInt(100) < 25) {
        for (final i in empty) {
          final t = [..._b];
          t[i] = 'O';
          if (_result(t) == 'O') return i;
        }
      }
      return empty[_gRng.nextInt(empty.length)];
    }
    int bestScore = -1000;
    final bestMoves = <int>[];
    for (final i in empty) {
      final t = [..._b];
      t[i] = 'O';
      final s = _minimax(t, false, 1);
      if (s > bestScore) {
        bestScore = s;
        bestMoves
          ..clear()
          ..add(i);
      } else if (s == bestScore) {
        bestMoves.add(i);
      }
    }
    return bestMoves[_gRng.nextInt(bestMoves.length)];
  }

  void _reset({bool first = false}) {
    if (!first) _compStarts = !_compStarts;
    setState(() {
      _b = List.filled(9, '');
      _win = [];
      _locked = false;
      _msg = _compStarts ? 'الحاسوب يبدأ...' : 'دورك، انت X';
    });
    if (_compStarts) {
      _locked = true;
      Future.delayed(const Duration(milliseconds: 500), _compMove);
    }
  }

  void _finish() {
    final r = _result(_b);
    if (r == '') return;
    _locked = true;
    _win = [];
    if (r == 'X' || r == 'O') {
      for (final l in _kLines) {
        if (_b[l[0]] == r && _b[l[1]] == r && _b[l[2]] == r) _win = l;
      }
    }
    if (r == 'X') {
      _wins++;
      _msg = '🎉 فزت! عاشت ايدك';
    } else if (r == 'O') {
      _losses++;
      _msg = 'الحاسوب فاز... حاول مرة ثانية';
    } else {
      _draws++;
      _msg = 'تعادل 🤝';
    }
  }

  void _compMove() {
    if (!mounted) return;
    if (_result(_b) != '') return;
    final m = _pickMove();
    setState(() {
      _b[m] = 'O';
      _locked = false;
      _finish();
      if (!_locked) _msg = 'دورك، انت X';
    });
  }

  void _tap(int i) {
    if (_locked || _b[i] != '') return;
    setState(() {
      _b[i] = 'X';
      _finish();
      if (!_locked) _msg = 'الحاسوب يفكر...';
    });
    if (!_locked) {
      _locked = true;
      Future.delayed(const Duration(milliseconds: 450), _compMove);
    }
  }

  Widget _cell(int i) {
    final v = _b[i];
    final isWin = _win.contains(i);
    return GestureDetector(
      onTap: () => _tap(i),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: isWin
                ? [kGoldLight, const Color(0xFFFFF5D2)]
                : [Colors.white, const Color(0xFFEEF3FF)],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isWin ? kGoldDeep : kGold.withOpacity(0.85),
            width: isWin ? 2.4 : 1.6,
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x2B0A1B52),
              blurRadius: 8,
              offset: Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.all(6),
        child: Piece3DWidget(mark: v, highlight: isWin),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(title: const Text('X - O')),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          ListView(
            padding: const EdgeInsets.all(18),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  ChoiceChip(
                    label: const Text('سهل'),
                    selected: !_hard,
                    selectedColor: kGoldLight,
                    onSelected: (_) {
                      setState(() => _hard = false);
                      _reset(first: true);
                    },
                  ),
                  const SizedBox(width: 10),
                  ChoiceChip(
                    label: const Text('صعب'),
                    selected: _hard,
                    selectedColor: kGoldLight,
                    onSelected: (_) {
                      setState(() => _hard = true);
                      _reset(first: true);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  gameChip('فوز: $_wins', color: Colors.green),
                  gameChip('تعادل: $_draws', color: kGoldDeep),
                  gameChip('خسارة: $_losses', color: Colors.red),
                ],
              ),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  _msg,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: kNight,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Center(
                child: Transform(
                  alignment: Alignment.center,
                  transform: Matrix4.identity()
                    ..setEntry(3, 2, 0.0011)
                    ..rotateX(-0.07),
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          kRoyal.withOpacity(0.08),
                          kNight.withOpacity(0.16),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: kGold, width: 2.0),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x360A1B52),
                          blurRadius: 18,
                          offset: Offset(0, 10),
                        ),
                      ],
                    ),
                    child: ConstrainedBox(
                      constraints:
                          const BoxConstraints(maxWidth: 340, maxHeight: 340),
                      child: AspectRatio(
                        aspectRatio: 1,
                        child: GridView.count(
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 3,
                          mainAxisSpacing: 10,
                          crossAxisSpacing: 10,
                          children: [for (int i = 0; i < 9; i++) _cell(i)],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              GradientButton(label: 'جولة جديدة', onPressed: () => _reset()),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------- فرز المياه الملونة (3D) ----------------------
const List<Color> _kWaterColors = [
  Color(0xFFE53935),
  Color(0xFF1E88E5),
  Color(0xFF43A047),
  Color(0xFFFDD835),
  Color(0xFF8E24AA),
  Color(0xFFFB8C00),
  Color(0xFFEC407A),
  Color(0xFF00ACC1),
  Color(0xFF6D4C41),
  Color(0xFF546E7A),
];

class WaterSortScreen extends StatefulWidget {
  const WaterSortScreen({super.key});

  @override
  State<WaterSortScreen> createState() => _WaterSortScreenState();
}

class _WaterSortScreenState extends State<WaterSortScreen> {
  static const int _cap = 4;
  int _level = 1;
  List<List<int>> _tubes = [];
  final List<List<List<int>>> _history = [];
  int _sel = -1;
  int _moves = 0;
  bool _won = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    final saved = await GameStore.getInt('water_level');
    _level = saved < 1 ? 1 : saved;
    _build();
  }

  void _build() {
    final colors = min(3 + (_level - 1) ~/ 2, _kWaterColors.length);
    List<List<int>> t;
    int guard = 0;
    do {
      final all = <int>[];
      for (int c = 0; c < colors; c++) {
        for (int k = 0; k < _cap; k++) {
          all.add(c);
        }
      }
      all.shuffle(_gRng);
      t = [];
      for (int i = 0; i < colors; i++) {
        t.add(all.sublist(i * _cap, (i + 1) * _cap));
      }
      t.add([]);
      t.add([]);
      guard++;
    } while (t.any((x) => x.length == _cap && x.every((v) => v == x[0])) &&
        guard < 50);
    setState(() {
      _tubes = t;
      _history.clear();
      _sel = -1;
      _moves = 0;
      _won = false;
    });
  }

  bool _solved() => _tubes.every(
        (t) => t.isEmpty || (t.length == _cap && t.every((v) => v == t[0])),
      );

  List<List<int>> _copy() => _tubes.map((t) => [...t]).toList();

  void _tap(int i) {
    if (_won) return;
    if (_sel == -1) {
      if (_tubes[i].isNotEmpty) setState(() => _sel = i);
      return;
    }
    if (_sel == i) {
      setState(() => _sel = -1);
      return;
    }
    final src = _tubes[_sel];
    final dst = _tubes[i];
    final can = src.isNotEmpty &&
        dst.length < _cap &&
        (dst.isEmpty || dst.last == src.last);
    if (!can) {
      setState(() => _sel = _tubes[i].isNotEmpty ? i : -1);
      return;
    }
    _history.add(_copy());
    final c = src.last;
    while (src.isNotEmpty && src.last == c && dst.length < _cap) {
      dst.add(src.removeLast());
    }
    setState(() {
      _sel = -1;
      _moves++;
      _won = _solved();
    });
    if (_won) _onWin();
  }

  Future<void> _onWin() async {
    final next = _level + 1;
    await GameStore.setInt('water_level', next);
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('🎉 أحسنت!'),
        content: Text('خلصت المرحلة $_level بـ $_moves حركة'),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              setState(() => _level = next);
              _build();
            },
            child: const Text('المرحلة التالية'),
          ),
        ],
      ),
    );
  }

  void _undo() {
    if (_history.isEmpty || _won) return;
    setState(() {
      _tubes = _history.removeLast();
      _sel = -1;
      if (_moves > 0) _moves--;
    });
  }

  Widget _tube(int i) {
    final t = _tubes[i];
    final selected = _sel == i;
    return GestureDetector(
      onTap: () => _tap(i),
      child: AnimatedPadding(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding:
            EdgeInsets.only(top: selected ? 0 : 14, bottom: selected ? 14 : 0),
        child: SizedBox(
          width: 56,
          height: 164,
          child: CustomPaint(
            painter: Tube3DPainter(
              layers: t,
              palette: _kWaterColors,
              selected: selected,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(title: const Text('فرز المياه')),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  gameChip('المرحلة $_level', color: kGoldDeep),
                  gameChip('الحركات: $_moves'),
                ],
              ),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  'اضغط أنبوب ثم الأنبوب اللي تريد تصب بيه، والهدف كل لون بأنبوب',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.black54, fontSize: 13),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Color(0xFFECEFF8)],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: kGold, width: 1.6),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x280A1B52),
                      blurRadius: 14,
                      offset: Offset(0, 7),
                    ),
                  ],
                ),
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [for (int i = 0; i < _tubes.length; i++) _tube(i)],
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _undo,
                      icon: const Icon(Icons.undo),
                      label: const Text('تراجع'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _build,
                      icon: const Icon(Icons.refresh),
                      label: const Text('إعادة'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------- محيبس (3D) ----------------------
class MehibesScreen extends StatefulWidget {
  const MehibesScreen({super.key});

  @override
  State<MehibesScreen> createState() => _MehibesScreenState();
}

class _MehibesScreenState extends State<MehibesScreen> {
  static const int _fists = 4;
  static const int _rounds = 6;

  int _round = 1; // الفردية: انت تخمّن، الزوجية: انت تخفي
  int _score = 0;
  int _ring = -1; // مكان الخاتم
  int _guess = -1; // التخمين
  bool _revealed = false;
  bool _done = false;
  final List<int> _myHides = [];

  bool get _youGuess => _round.isOdd;

  @override
  void initState() {
    super.initState();
    _prepare();
  }

  void _prepare() {
    _ring = _youGuess ? _gRng.nextInt(_fists) : -1;
    _guess = -1;
    _revealed = false;
  }

  int _compGuess() {
    if (_myHides.isNotEmpty && _gRng.nextInt(100) < 45) {
      final counts = List.filled(_fists, 0);
      for (final h in _myHides) {
        counts[h]++;
      }
      int best = 0;
      for (int i = 1; i < _fists; i++) {
        if (counts[i] > counts[best]) best = i;
      }
      return best;
    }
    return _gRng.nextInt(_fists);
  }

  void _tap(int i) {
    if (_revealed) return;
    if (_youGuess) {
      setState(() {
        _guess = i;
        _revealed = true;
        if (i == _ring) _score++;
      });
    } else {
      final g = _compGuess();
      setState(() {
        _ring = i;
        _guess = g;
        _revealed = true;
        _myHides.add(i);
        if (g != i) _score++;
      });
    }
  }

  void _next() {
    if (_round >= _rounds) {
      setState(() => _done = true);
      return;
    }
    setState(() {
      _round++;
      _prepare();
    });
  }

  void _restart() {
    setState(() {
      _round = 1;
      _score = 0;
      _done = false;
      _myHides.clear();
      _prepare();
    });
  }

  String get _info {
    if (!_revealed) {
      return _youGuess
          ? 'الحاسوب خبّى الخاتم، خمّن بأي قبضة هو'
          : 'دورك تخبّي: اختار القبضة اللي تخبّي بيها الخاتم';
    }
    if (_youGuess) {
      return _guess == _ring
          ? '🎉 لگيته! نقطة إلك'
          : 'ما لگيته... الخاتم كان بقبضة ثانية';
    }
    return _guess != _ring
        ? '😎 الحاسوب ما لگاه! نقطة إلك'
        : 'الحاسوب لگى الخاتم، نقطة إله';
  }

  Widget _fist(int i) {
    String face = '✊';
    Color border = kGold;
    List<Color> sphereColors = [Colors.white, const Color(0xFFE7EEFF)];
    if (_revealed) {
      if (i == _ring) {
        face = '💍';
        border = kTurquoise;
        sphereColors = [const Color(0xFFE0FFF9), const Color(0xFFA7F3E6)];
      }
      if (i == _guess && i != _ring) {
        border = Colors.red;
        sphereColors = [const Color(0xFFFFEBEB), const Color(0xFFFFCACA)];
      }
    }
    return GestureDetector(
      onTap: () => _tap(i),
      child: AnimatedScale(
        duration: const Duration(milliseconds: 220),
        scale: _revealed && i == _ring ? 1.09 : 1.0,
        child: Container(
          width: 82,
          height: 82,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: RadialGradient(
              center: const Alignment(-0.35, -0.35),
              radius: 0.9,
              colors: sphereColors,
            ),
            border: Border.all(color: border, width: 3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x3B0A1B52),
                blurRadius: 12,
                offset: Offset(0, 7),
              ),
            ],
          ),
          alignment: Alignment.center,
          child: Text(face, style: const TextStyle(fontSize: 38)),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_done) {
      final won = _score > _rounds / 2;
      final draw = _score * 2 == _rounds;
      body = ListView(
        padding: const EdgeInsets.all(22),
        children: [
          const SizedBox(height: 20),
          Center(
            child: Orb3D(
              emoji: won ? '🏆' : (draw ? '🤝' : '💪'),
              c1: kGoldDeep,
              c2: kGold,
              size: 94,
            ),
          ),
          const SizedBox(height: 14),
          Center(
            child: Text(
              won ? 'فزت بالمحيبس!' : (draw ? 'تعادل' : 'الحاسوب فاز هالمرة'),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: kNight,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Center(
            child: gameChip(
              'نقاطك $_score  -  نقاط الحاسوب ${_rounds - _score}',
              color: kGoldDeep,
            ),
          ),
          const SizedBox(height: 26),
          GradientButton(label: 'العب مرة ثانية', onPressed: _restart),
        ],
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.all(18),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              gameChip('الجولة $_round / $_rounds'),
              gameChip('نقاطك: $_score', color: kGoldDeep),
            ],
          ),
          const SizedBox(height: 20),
          const Center(child: Orb3D(emoji: '💍', c1: kGoldDeep, c2: kGold, size: 78)),
          const SizedBox(height: 12),
          Center(
            child: Text(
              _info,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.bold,
                color: kNight,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 22),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFFDFBF5), Color(0xFFEAE0C5)],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: kGold, width: 1.8),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x300A1B52),
                  blurRadius: 14,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 14,
              runSpacing: 14,
              children: [for (int i = 0; i < _fists; i++) _fist(i)],
            ),
          ),
          const SizedBox(height: 30),
          if (_revealed)
            GradientButton(
              label: _round >= _rounds ? 'النتيجة' : 'الجولة التالية',
              onPressed: _next,
            ),
        ],
      );
    }
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(title: const Text('محيبس')),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          body,
        ],
      ),
    );
  }
}
