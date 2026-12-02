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
import 'package:google_fonts/google_fonts.dart';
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

const Color kRoyal = Color(0xFF2146C7);
const Color kTurquoise = Color(0xFF00D4B8);
const Color kGold = Color(0xFFE6B143);
const Color kBeige = Color(0xFFFBF6EA);

const Color kNight = Color(0xFF091A55);
const Color kGoldLight = Color(0xFFFFE29A);
const Color kGoldDeep = Color(0xFFBF8A22);
const Color kViolet = Color(0xFF7C3AED);
const Color kCoral = Color(0xFFFF6B6B);

const LinearGradient kHeaderGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [kNight, Color(0xFF1B3AA8), Color(0xFF2E6BE6)],
);
const LinearGradient kGoldGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFFF0B8), kGold, kGoldDeep],
);
const LinearGradient kMineGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xFF14E3C6), Color(0xFF00B89C), Color(0xFF008E8A)],
);
const LinearGradient kLuxuryBgGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFFFFCF3), kBeige, Color(0xFFF3E7CC)],
);

// نمط هندسي عباسي: نجوم ثمانية متشابكة مع معينات صغيرة بينها
class GeoPatternPainter extends CustomPainter {
  final Color color;
  final double cell;
  GeoPatternPainter({required this.color, this.cell = 46});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    for (double y = 0; y < size.height + cell; y += cell) {
      for (double x = 0; x < size.width + cell; x += cell) {
        _star(canvas, p, Offset(x, y), cell * 0.43);
        _diamond(canvas, p, Offset(x + cell / 2, y + cell / 2), cell * 0.12);
      }
    }
  }

  void _diamond(Canvas canvas, Paint p, Offset o, double r) {
    final path = Path()
      ..moveTo(o.dx, o.dy - r)
      ..lineTo(o.dx + r, o.dy)
      ..lineTo(o.dx, o.dy + r)
      ..lineTo(o.dx - r, o.dy)
      ..close();
    canvas.drawPath(path, p);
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
    this.color = const Color(0x1EFFFFFF),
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

// خلفية فاخرة: تدرج دافئ + هالات ملونة + زخارف + بوابة عشتار بشفافية
class LuxuryBackdrop extends StatelessWidget {
  const LuxuryBackdrop({super.key});

  static Widget _blob(double s, Color c, double a) => Container(
        width: s,
        height: s,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [c.withOpacity(a), c.withOpacity(0)],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(decoration: const BoxDecoration(gradient: kLuxuryBgGradient)),
            Positioned(top: -90, left: -70, child: _blob(270, kTurquoise, 0.22)),
            Positioned(top: 200, right: -110, child: _blob(290, kViolet, 0.10)),
            Positioned(bottom: -70, left: -40, child: _blob(270, kGold, 0.24)),
            Positioned(bottom: 130, right: -80, child: _blob(230, kCoral, 0.10)),
            CustomPaint(
              painter: GeoPatternPainter(
                color: const Color(0x162146C7),
                cell: 54,
              ),
            ),
            const IshtarWatermark(),
          ],
        ),
      ),
    );
  }
}

// ظهور متدرج مع انزلاق خفيف (للقوائم والبطاقات)
class FadeSlideIn extends StatelessWidget {
  final int index;
  final Widget child;
  const FadeSlideIn({super.key, required this.child, this.index = 0});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 380 + min(index, 7) * 70),
      curve: Curves.easeOutCubic,
      builder: (_, t, c) => Opacity(
        opacity: t,
        child: Transform.translate(offset: Offset(0, 22 * (1 - t)), child: c),
      ),
      child: child,
    );
  }
}

// انتقال عصري بين الشاشات: تلاشي + انزلاق + تكبير خفيف
class IqPageTransitions extends PageTransitionsBuilder {
  const IqPageTransitions();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: SlideTransition(
        position: Tween<Offset>(
          begin: const Offset(0.08, 0.0),
          end: Offset.zero,
        ).animate(curved),
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(curved),
          child: child,
        ),
      ),
    );
  }
}

// قوس عراقي مدبب بإطار ثلاثي الأبعاد ولمعة ذهبية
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
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x660A1B52),
            blurRadius: 22,
            offset: Offset(0, 10),
          ),
          BoxShadow(
            color: Color(0x66FFE29A),
            blurRadius: 16,
            offset: Offset(0, -2),
          ),
        ],
      ),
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
              padding: const EdgeInsets.all(4.5),
              child: ClipPath(
                clipper: ArchClipper(),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, Color(0xFFFFF6DC)],
                    ),
                  ),
                  child: child,
                ),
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

  Widget _line(List<Color> colors) => Expanded(
        child: Container(
          height: 1.6,
          decoration: BoxDecoration(gradient: LinearGradient(colors: colors)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          _line(const [Color(0x00E6B143), kGold, kGoldLight]),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: kGold.withOpacity(0.6)),
            ),
            child: Transform.rotate(
              angle: pi / 4,
              child: Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  gradient: kGoldGradient,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _line(const [kGoldLight, kGold, Color(0x00E6B143)]),
        ],
      ),
    );
  }
}

// بطاقة فاخرة: اطار ذهبي معدني + معينات زخرفية في الزوايا + ظل ملون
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

  Widget _gem() => IgnorePointer(
        child: Transform.rotate(
          angle: pi / 4,
          child: Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              gradient: kGoldGradient,
              borderRadius: BorderRadius.circular(1.5),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        gradient: kGoldGradient,
        borderRadius: BorderRadius.circular(22),
        boxShadow: const [
          BoxShadow(
            color: Color(0x332146C7),
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
          BoxShadow(
            color: Color(0x40E6B143),
            blurRadius: 8,
            offset: Offset(0, 3),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Colors.white, Color(0xFFFFFDF7), Color(0xFFFBF1DA)],
          ),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            Material(
              type: MaterialType.transparency,
              child: Padding(padding: padding, child: child),
            ),
            Positioned(top: 6, right: 6, child: _gem()),
            Positioned(bottom: 6, left: 6, child: _gem()),
          ],
        ),
      ),
    );
  }
}

class GradientButton extends StatefulWidget {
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
  State<GradientButton> createState() => _GradientButtonState();
}

class _GradientButtonState extends State<GradientButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shine;
  bool _down = false;

  @override
  void initState() {
    super.initState();
    _shine = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();
  }

  @override
  void dispose() {
    _shine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: widget.onPressed == null ? 0.75 : 1,
      child: Listener(
        onPointerDown: (_) => setState(() => _down = true),
        onPointerUp: (_) => setState(() => _down = false),
        onPointerCancel: (_) => setState(() => _down = false),
        child: AnimatedScale(
          scale: _down ? 0.97 : 1,
          duration: const Duration(milliseconds: 120),
          child: Container(
            width: double.infinity,
            height: 58,
            decoration: BoxDecoration(
              gradient: kHeaderGradient,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: kGoldLight, width: 1.8),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x662146C7),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
                BoxShadow(
                  color: Color(0x40E6B143),
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(18),
                      child: LayoutBuilder(
                        builder: (ctx, c) => AnimatedBuilder(
                          animation: _shine,
                          builder: (_, __) {
                            final x = -80 + (c.maxWidth + 160) * _shine.value;
                            return Transform.translate(
                              offset: Offset(x, 0),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Transform.rotate(
                                  angle: 0.4,
                                  child: Container(
                                    width: 34,
                                    height: 110,
                                    color: Colors.white.withOpacity(0.17),
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 2,
                  left: 16,
                  right: 16,
                  child: IgnorePointer(
                    child: Container(
                      height: 12,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Colors.white.withOpacity(0.3),
                            Colors.white.withOpacity(0.0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: widget.onPressed,
                    child: Center(
                      child: widget.loading
                          ? const SizedBox(
                              width: 24,
                              height: 24,
                              child: CircularProgressIndicator(
                                color: kGoldLight,
                                strokeWidth: 2.6,
                              ),
                            )
                          : Text(
                              widget.label,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 19,
                                fontWeight: FontWeight.bold,
                                letterSpacing: 0.5,
                                shadows: [
                                  Shadow(
                                    color: Color(0x66000000),
                                    blurRadius: 4,
                                    offset: Offset(0, 1.5),
                                  ),
                                ],
                              ),
                            ),
                    ),
                  ),
                ),
              ],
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
        const GeoPattern(color: Color(0x26FFE29A), cell: 44),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.white.withOpacity(0.16),
                    Colors.white.withOpacity(0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            height: 3.5,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [kGoldDeep, kGoldLight, kGold, kGoldLight, kGoldDeep],
              ),
              boxShadow: [
                BoxShadow(
                  color: Color(0x80E6B143),
                  blurRadius: 8,
                  offset: Offset(0, -1),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

InputDecoration iqInput(String hint, {Widget? suffix}) {
  OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(color: Colors.black38),
    filled: true,
    fillColor: Colors.white,
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
    border: b(kGold, 1.3),
    enabledBorder: b(kGold.withOpacity(0.7), 1.3),
    focusedBorder: b(kTurquoise, 2.2),
  );
}

Widget iqLabel(String t) => Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 5,
              height: 17,
              margin: const EdgeInsets.only(left: 7),
              decoration: BoxDecoration(
                gradient: kGoldGradient,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            Text(
              t,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: kRoyal,
              ),
            ),
          ],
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
      await ApiClient.rpc('iq_register_device', {'p_token': token});
      return;
    } catch (_) {}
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
        if (LocalStore.token.isNotEmpty) 'x-iq-token': LocalStore.token,
      };

  // استدعاء دالة على الخادم (RPC). FormatException = رفض من الخادم برسالته
  static Future<dynamic> rpc(String fn, Map<String, dynamic> args) async {
    final errors = <String>[];
    for (final i in _order) {
      final base = kApiBaseUrls[i];
      try {
        final res = await http
            .post(
              Uri.parse('$base/rest/v1/rpc/$fn'),
              headers: _headers,
              body: jsonEncode(args),
            )
            .timeout(const Duration(seconds: 12));
        if (res.statusCode == 404 || res.statusCode >= 500) {
          errors.add('[$base] HTTP ${res.statusCode}');
          continue;
        }
        _preferred = i;
        final body = utf8.decode(res.bodyBytes);
        if (res.statusCode < 200 || res.statusCode >= 300) {
          var m = body;
          try {
            m = (jsonDecode(body) as Map)['message'].toString();
          } catch (_) {}
          throw FormatException(m);
        }
        if (body.trim().isEmpty) return null;
        return jsonDecode(body);
      } on FormatException {
        rethrow;
      } catch (e) {
        errors.add('[$base] $e');
      }
    }
    throw Exception(errors.join('\n'));
  }

  // يجدد جلسة الدخول. false فقط اذا قال الخادم صراحة ان الجلسة غير صالحة.
  // عند تعذر الاتصال نعتبرها صالحة حتى لا نخرج المستخدم بسبب الشبكة.
  static Future<bool> renewSession() async {
    try {
      final r = await rpc('iq_renew', {});
      return r != null && '$r'.isNotEmpty;
    } on FormatException {
      return true;
    } catch (_) {
      return true;
    }
  }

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
  static String token = '';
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
    await p.setString('iqToken', token);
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
    token = p.getString('iqToken') ?? '';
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
    return personalNumber.length == 9 && name.isNotEmpty && token.isNotEmpty;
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
    '😀', '😃', '😄', '😁', '😆', '😅', '😂', '🤣', '😊', '😇', '🙂', '🙃',
    '😉', '😌', '😍', '🥰', '😘', '😗', '😙', '😚', '😋', '😛', '😝', '😜',
    '🤪', '🤨', '🧐', '🤓', '😎', '🤩', '🥳', '😏', '😒', '😞', '😔', '😟',
    '😕', '🙁', '😣', '😖', '😫', '😩', '🥺', '😢', '😭', '😤', '😠', '😡',
    '🤬', '🤯', '😳', '🥵', '🥶', '😱', '😨', '😰', '😥', '😓', '🤗', '🤔',
    '🤭', '🤫', '🤥', '😶', '😐', '😑', '😬', '🙄', '😯', '😦', '😧', '😮',
    '😲', '🥱', '😴', '🤤', '😪', '😵', '🤐', '🥴', '🤢', '🤮', '🤧', '😷',
    '🤒', '🤕', '🤑', '🤠', '😈', '👿', '👹', '👺', '🤡', '💩', '👻', '💀',
    '👽', '🤖',
  ]),
  EmojiTab('👋 أيدي', [
    '👋', '🤚', '🖐️', '✋', '🖖', '👌', '✌️', '🤞', '🤟', '🤘', '🤙', '👈',
    '👉', '👆', '👇', '☝️', '👍', '👎', '✊', '👊', '🤛', '🤜', '👏', '🙌',
    '👐', '🤲', '🤝', '🙏', '✍️', '💅', '🤳', '💪', '👀', '👁️', '👅', '👄',
    '🧠', '👑', '🎩', '👓', '🕶️', '💍', '👔', '👗',
  ]),
  EmojiTab('❤️ قلوب', [
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💔', '❣️', '💕',
    '💞', '💓', '💗', '💖', '💘', '💝', '💟', '✨', '⭐', '🌟', '💫', '🔥',
    '💥', '💯', '✅', '❌', '❗', '❓', '💢', '💤', '🎵', '🎶', '🔔', '🧿',
    '☪️', '🌙', '☮️', '♾️',
  ]),
  EmojiTab('🍽️ طعام', [
    '☕', '🍵', '🥛', '🍞', '🥐', '🥖', '🧀', '🍳', '🥞', '🥓', '🥩', '🍗',
    '🍖', '🌭', '🍔', '🍟', '🍕', '🥪', '🌮', '🌯', '🥗', '🍝', '🍜', '🍲',
    '🍛', '🍣', '🍚', '🍤', '🍢', '🥙', '🍎', '🍉', '🍇', '🍓', '🍒', '🍑',
    '🍍', '🥭', '🍌', '🍊', '🍋', '🥥', '🥑', '🍅', '🥕', '🌽', '🌶️', '🥔',
    '🍯', '🍰', '🎂', '🍪', '🍫', '🍬', '🍦', '🍩', '🍿', '🥤', '🍽️',
  ]),
  EmojiTab('🐪 طبيعة', [
    '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼', '🦁', '🐯', '🐮', '🐷',
    '🐸', '🐵', '🐔', '🐧', '🐦', '🦅', '🦉', '🦇', '🐴', '🦄', '🐝', '🦋',
    '🐢', '🐍', '🐬', '🐳', '🐟', '🐙', '🦀', '🐪', '🐫', '🦒', '🐘', '🌴',
    '🌳', '🌵', '🌹', '🌺', '🌻', '🌼', '🌷', '🍀', '🌍', '🌙', '☀️', '🌈',
    '☁️', '🌧️', '⛈️', '❄️', '🌊',
  ]),
  EmojiTab('⚽ نشاط', [
    '⚽', '🏀', '🏈', '🎾', '🏐', '🏉', '🎱', '🏓', '🥊', '🏹', '🎯', '🎮',
    '🕹️', '🎲', '🧩', '🎨', '🎬', '🎤', '🎧', '🎸', '🎹', '🥁', '🏆', '🥇',
    '🥈', '🥉', '🏅', '🎉', '🎊', '🎁', '🎈', '🎂',
  ]),
  EmojiTab('🚗 أشياء', [
    '🚗', '🚕', '🚌', '✈️', '🚀', '🚢', '⛵', '🏠', '🏢', '🕌', '🕋', '⛪',
    '🏰', '🗼', '🌉', '🌅', '🌄', '📱', '💻', '⌚', '📷', '🔦', '💡', '📚',
    '✏️', '📌', '📍', '🔑', '💰', '💳', '💎', '🎒', '🧳', '☂️',
  ]),
  EmojiTab('🇮🇶 أعلام', [
    '🇮🇶', '🇸🇦', '🇰🇼', '🇦🇪', '🇶🇦', '🇧🇭', '🇴🇲', '🇯🇴', '🇱🇧', '🇸🇾',
    '🇪🇬', '🇲🇦', '🇩🇿', '🇹🇳', '🇱🇾', '🇸🇩', '🇾🇪', '🇵🇸', '🇹🇷', '🇮🇷',
    '🏺', '🌴', '🕌', '🌙', '🐪', '☕', '🍵', '🧿', '🌉', '🛶',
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
  IqSticker('تدلل', '👑', kGoldDeep),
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
  IqSticker('ماكو مثلك', '🌟', kGoldDeep),
  IqSticker('عراقي وافتخر', '🇮🇶', Color(0xFFC0392B)),
  // ملصقات جديدة
  IqSticker('هلا بيك', '🌹', Color(0xFFD81B60)),
  IqSticker('مرحبتين', '🤗', Color(0xFFF57C00)),
  IqSticker('تعال گهوة', '☕', Color(0xFF6D4C41)),
  IqSticker('ما شاء الله', '🧿', Color(0xFF0277BD)),
  IqSticker('الله يحفظك', '🤲', Color(0xFF00695C)),
  IqSticker('يسلمو ايدك', '🙌', Color(0xFF2E7D32)),
  IqSticker('مبروك', '🎊', Color(0xFF8E24AA)),
  IqSticker('عيدكم مبارك', '🌙', Color(0xFF1565C0)),
  IqSticker('رمضان كريم', '🕌', Color(0xFF4527A0)),
  IqSticker('كل عام وانتم بخير', '🎉', Color(0xFFEF6C00)),
  IqSticker('صح لسانك', '👍', Color(0xFF388E3C)),
  IqSticker('حياك الله', '🌴', Color(0xFF00897B)),
  IqSticker('زين', '👌', Color(0xFF5E35B1)),
  IqSticker('تمام', '✅', Color(0xFF2E7D32)),
  IqSticker('ماكو مشكلة', '😌', Color(0xFF00838F)),
  IqSticker('لحظة', '⏳', Color(0xFF6A1B9A)),
  IqSticker('اني جاي', '🏃', Color(0xFFD84315)),
  IqSticker('وين انت؟', '👀', Color(0xFF283593)),
  IqSticker('اشتقتلك', '💞', Color(0xFFC2185B)),
  IqSticker('الله وياك', '🤍', Color(0xFF455A64)),
  IqSticker('يا حلو', '😍', Color(0xFFE91E63)),
  IqSticker('ضحكتني', '😂', Color(0xFFF9A825)),
  IqSticker('خوش سالفة', '😄', Color(0xFFEF6C00)),
  IqSticker('يا ويلي', '😱', Color(0xFFB71C1C)),
  IqSticker('عاشت الاسامي', '💫', Color(0xFF7B1FA2)),
  IqSticker('بغداد', '🌉', Color(0xFF1A237E)),
  IqSticker('البصرة', '🌴', Color(0xFF00796B)),
  IqSticker('كربلاء', '🕌', Color(0xFF004D40)),
  IqSticker('دلة وقهوة', '☕', Color(0xFF4E342E)),
  IqSticker('سمچ مسگوف', '🐟', Color(0xFF0277BD)),
  IqSticker('باچة', '🍲', Color(0xFFBF360C)),
  IqSticker('كباب', '🍢', Color(0xFFD84315)),
  IqSticker('اسود الرافدين', '🦁', Color(0xFFB8860B)),
  IqSticker('دجلة والفرات', '🌊', Color(0xFF0288D1)),
  IqSticker('بابل', '🏺', Color(0xFF8D6E63)),
  IqSticker('كرة وجنون', '⚽', Color(0xFF2E7D32)),
];

IqSticker? findSticker(String text) {
  for (final s in kStickers) {
    if (s.text == text) return s;
  }
  return null;
}

// ملصق عراقي فاخر: تدرج لوني + زخارف + اطار ذهبي مزدوج + اشراقة خلف الرمز
Widget stickerCard(IqSticker s) {
  final light = shadeColor(s.color, 0.14);
  final dark = shadeColor(s.color, -0.16);
  return Container(
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [light, s.color, dark],
      ),
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: kGoldLight, width: 2),
      boxShadow: [
        BoxShadow(
          color: s.color.withOpacity(0.45),
          blurRadius: 10,
          offset: const Offset(0, 5),
        ),
      ],
    ),
    child: ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const GeoPattern(color: Color(0x2AFFFFFF), cell: 30),
          Positioned(
            top: -18,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Colors.white.withOpacity(0.34),
                      Colors.white.withOpacity(0.0),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 5,
            right: 5,
            child: Transform.rotate(
              angle: pi / 4,
              child: Container(width: 6, height: 6, color: kGoldLight),
            ),
          ),
          Positioned(
            bottom: 5,
            left: 5,
            child: Transform.rotate(
              angle: pi / 4,
              child: Container(width: 6, height: 6, color: kGoldLight),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(6),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  s.emoji,
                  style: const TextStyle(
                    fontSize: 34,
                    shadows: [
                      Shadow(
                        color: Color(0x66000000),
                        blurRadius: 6,
                        offset: Offset(0, 3),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 3),
                Flexible(
                  child: Text(
                    s.text,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.reemKufi(
                      color: Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      height: 1.15,
                      shadows: const [
                        Shadow(
                          color: Color(0x88000000),
                          blurRadius: 4,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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

  Widget _tabBtn(String label, bool on, VoidCallback tap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
      child: GestureDetector(
        onTap: tap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            gradient: on ? kGoldGradient : null,
            color: on ? null : Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: on ? kGoldDeep : kGold.withOpacity(0.5),
              width: 1.3,
            ),
            boxShadow: on
                ? const [
                    BoxShadow(
                      color: Color(0x55E6B143),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 14,
              color: on ? kNight : kRoyal,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final last = kEmojiTabs.length;
    return Container(
      height: 300,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color(0xFFFBF1DA)],
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border(top: BorderSide(color: kGold, width: 2)),
        boxShadow: [
          BoxShadow(
            color: Color(0x332146C7),
            blurRadius: 16,
            offset: Offset(0, -5),
          ),
        ],
      ),
      child: Column(
        children: [
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              children: [
                _tabBtn('🇮🇶 ملصقات عراقية', _tab == last, () {
                  setState(() => _tab = last);
                }),
                for (int i = 0; i < last; i++)
                  _tabBtn(kEmojiTabs[i].title, _tab == i, () {
                    setState(() => _tab = i);
                  }),
              ],
            ),
          ),
          Expanded(
            child: _tab < last
                ? GridView.count(
                    crossAxisCount: 8,
                    padding: const EdgeInsets.all(8),
                    children: [
                      for (final e in kEmojiTabs[_tab].items)
                        InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => widget.onEmoji(e),
                          child: Center(
                            child: Text(e, style: const TextStyle(fontSize: 27)),
                          ),
                        ),
                    ],
                  )
                : GridView.count(
                    crossAxisCount: 3,
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
                    mainAxisSpacing: 10,
                    crossAxisSpacing: 10,
                    childAspectRatio: 1.08,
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
        textTheme: GoogleFonts.tajawalTextTheme(),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: IqPageTransitions(),
            TargetPlatform.iOS: IqPageTransitions(),
          },
        ),
        appBarTheme: AppBarTheme(
          titleTextStyle: GoogleFonts.reemKufi(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: kNight,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: kGold.withOpacity(0.6)),
          ),
          contentTextStyle: GoogleFonts.tajawal(color: Colors.white, fontSize: 14),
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

class _OrnamentRingPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final r = s.width / 2 - 8;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = kGoldLight.withOpacity(0.5),
    );
    canvas.drawCircle(
      c,
      r - 10,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = kGoldLight.withOpacity(0.3),
    );
    for (int i = 0; i < 24; i++) {
      final a = i * 2 * pi / 24;
      final big = i.isEven;
      final p = c + Offset(cos(a) * r, sin(a) * r);
      final d = big ? 6.0 : 3.5;
      final path = Path()
        ..moveTo(p.dx, p.dy - d)
        ..lineTo(p.dx + d, p.dy)
        ..lineTo(p.dx, p.dy + d)
        ..lineTo(p.dx - d, p.dy)
        ..close();
      canvas.drawPath(
        path,
        Paint()..color = big ? kGoldLight : kGold.withOpacity(0.8),
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _SplashGateState extends State<SplashGate>
    with SingleTickerProviderStateMixin {
  late final AnimationController _spin;

  @override
  void initState() {
    super.initState();
    _spin = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 16),
    )..repeat();
    _check();
  }

  @override
  void dispose() {
    _spin.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    await Future.delayed(const Duration(milliseconds: 500));
    var has = await LocalStore.load();
    if (has) {
      final ok = await ApiClient.renewSession();
      if (!ok) {
        LocalStore.token = '';
        await LocalStore.save();
        has = false;
      }
    }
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
            const GeoPattern(color: Color(0x22FFE29A), cell: 50),
            Positioned(top: -90, right: -70, child: LuxuryBackdrop._blob(300, kTurquoise, 0.35)),
            Positioned(bottom: -100, left: -70, child: LuxuryBackdrop._blob(300, kGold, 0.30)),
            Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOutCubic,
                builder: (c, v, child) => Opacity(
                  opacity: v,
                  child: Transform.scale(scale: 0.86 + 0.14 * v, child: child),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Stack(
                      alignment: Alignment.center,
                      children: [
                        SizedBox(
                          width: 250,
                          height: 250,
                          child: RotationTransition(
                            turns: _spin,
                            child: CustomPaint(painter: _OrnamentRingPainter()),
                          ),
                        ),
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
                      ],
                    ),
                    const SizedBox(height: 14),
                    ShaderMask(
                      blendMode: BlendMode.srcIn,
                      shaderCallback: (r) => const LinearGradient(
                        colors: [Colors.white, kGoldLight, Colors.white],
                      ).createShader(r),
                      child: Text(
                        'شلونكم چات',
                        style: GoogleFonts.reemKufi(
                          fontSize: 42,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'IQ',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: kGoldLight,
                        letterSpacing: 10,
                      ),
                    ),
                    const SizedBox(height: 18),
                    const SizedBox(width: 130, child: OrnamentDivider()),
                    const SizedBox(height: 10),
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

  // _registerOld : الدخول القديم حُذف، والدخول الان عبر الدالة الآمنة iq_enter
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
    try {
      // بدون رمز قديم: الدخول لا يحتاج جلسة سابقة
      LocalStore.token = '';
      final r = await ApiClient.rpc('iq_enter', {'p_name': name, 'p_pass': pass});
      final m = r as Map;
      final pn = '${m['personal_number']}';
      final tk = '${m['token'] ?? ''}';
      final created = m['created'] == true;
      if (tk.isEmpty) {
        throw const FormatException('no_token');
      }
      LocalStore.name = name;
      LocalStore.password = '';
      LocalStore.personalNumber = pn;
      LocalStore.token = tk;
      LocalStore.status = '${m['status'] ?? ''}';
      await LocalStore.save();
      if (!mounted) return;
      setState(() => _loading = false);
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => created
              ? Screen2PersonalNumber(number: pn)
              : const Screen4Contacts(),
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _msg = e.message == 'wrong_password'
            ? 'كلمة المرور غير صحيحة لهذا الاسم'
            : 'تعذر التسجيل: ${e.message}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _msg = 'تعذر الاتصال بالخادم، تحقق من الانترنت وحاول لاحقا.\n$e';
      });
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
          const LuxuryBackdrop(),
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
          const LuxuryBackdrop(),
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
  Timer? _inviteTimer;
  bool _inviteBusy = false;
  final Set<String> _seenInvites = {};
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
    _inviteTimer = Timer.periodic(
      const Duration(seconds: 3),
      (_) => _checkInvites(),
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    _inviteTimer?.cancel();
    _tab.dispose();
    super.dispose();
  }

  void _snack(String t, {int seconds = 3}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), duration: Duration(seconds: seconds)),
    );
  }

  Future<void> _checkInvites() async {
    if (_inviteBusy || !mounted) return;
    _inviteBusy = true;
    try {
      final list = await Challenges.pendingForMe();
      for (final c in list) {
        final id = '${c['id']}';
        if (_seenInvites.contains(id)) continue;
        _seenInvites.add(id);
        if (!mounted) break;
        await _showInvite(Map.from(c as Map));
      }
    } catch (_) {}
    _inviteBusy = false;
  }

  Future<void> _showInvite(Map c) async {
    final from = '${c['challenger_number']}';
    var name = from;
    for (final f in _contacts) {
      if ('${f['friend_number']}' == from) name = '${f['name']}';
    }
    final type = '${c['game_type']}';
    Alerts.ping();
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (d) => AlertDialog(
        title: const Text('🎮 تحدٍّ جديد'),
        content: Text('$name يتحداك بلعبة ${gameTitleOf(type)}'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('رفض'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('قبول'),
          ),
        ],
      ),
    );
    if (ok == null || !mounted) return;
    try {
      final cur = await Challenges.get(c['id']);
      if (cur == null || '${cur['status']}' != 'pending') {
        _snack('انتهى هذا التحدي');
        return;
      }
      if (ok) {
        await Challenges.patch(c['id'], {'status': 'accepted'});
        cur['status'] = 'accepted';
        if (!mounted) return;
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => buildChallengeGame(
              cur,
              iAmChallenger: false,
              oppNumber: from,
              oppName: name,
            ),
          ),
        );
      } else {
        await Challenges.patch(c['id'], {'status': 'declined'});
      }
    } catch (e) {
      _snack('تعذر الرد على التحدي\n$e', seconds: 6);
    }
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
      await ApiClient.rpc('iq_add_friend', {'p_friend': result});
    } catch (_) {
      // احتياط: اذا لم تكن دالة الخادم جاهزة بعد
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
    }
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
         
