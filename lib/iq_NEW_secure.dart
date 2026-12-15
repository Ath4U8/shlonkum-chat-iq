import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:android_id/android_id.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:image_picker/image_picker.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:record/record.dart' as rec;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:geolocator/geolocator.dart';
import 'package:adhan/adhan.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:vibration/vibration.dart';
import 'package:video_player/video_player.dart';

part 'sfx.dart';
part 'game_memory.dart';
part 'game_dominoes.dart';
part 'game_bubbles.dart';
part 'game_snakes.dart';

// عناوين الخادم بالترتيب: الوسيط (Cloudflare Worker) اولا ثم Supabase مباشرة
const List<String> kApiBaseUrls = [
  'https://iq-api.a00072288.workers.dev',
  'https://iavjvqdiuguexrimwptl.supabase.co',
];
// جداول هذا التطبيق منفصلة عن جداول التطبيقات الاخرى بنفس مشروع Supabase
const String kTablePrefix = 'iq_';
const String kAdminNumber = '278311971';
// حساب الإدارة الرسمي: تصل منه التنبيهات والإعلانات بدل رقم المدير
const String kSystemNumber = '000000001';
const String kSystemName = 'إدارة شلونكم چات-IQ';
const String kApiAnonKey = 'sb_publishable_YR6CKxgZomq-bnH5bFRN4g_IC9Wecr8';
// رابط سياسة الخصوصية (صفحة GitHub Pages). عدّله اذا استضفتها في مكان اخر
const String kPrivacyUrl = 'https://ath4u8.github.io/shlonkum-privacy/';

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
  colors: [Color(0xFFD9F1FF), Color(0xFFC2E8FF), Color(0xFFABDDFF)],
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
    // تصميم عصري نظيف: بطاقة بيضاء، زوايا مدوّرة، ظل خفيف
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFF0E9D8), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14091A55),
            blurRadius: 14,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(padding: padding, child: child),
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
const int kOfflineAfterSeconds = 10;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Sfx.load();
  runApp(const ShlonkumApp());
  // تهيئة الاعلانات بعد فتح التطبيق (بدون await) حتى لا تؤخر الاقلاع
  Ads.bootstrap();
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

  // يزداد كل مرة يصل اشعار والتطبيق مفتوح؛ الشاشات تستمع له وتحدّث نفسها فوراً
  static final ValueNotifier<int> inbox = ValueNotifier<int>(0);

  // يهيئ Firebase ويطلب صلاحية الاشعارات ويسجل رمز هذا الجهاز على الخادم
  static Future<void> init() async {
    if (_ready || _starting) return;
    _starting = true;
    try {
      await Firebase.initializeApp();
      FirebaseMessaging.onBackgroundMessage(iqBackgroundHandler);
      final fm = FirebaseMessaging.instance;
      await fm.requestPermission(alert: true, badge: true, sound: true);
      // التطبيق مفتوح: النظام لا يعرض الاشعار بنفسه، فنشغّل الصوت ونحدّث الشاشات
      FirebaseMessaging.onMessage.listen((m) {
        Alerts.ping();
        inbox.value++;
      });
      fm.onTokenRefresh.listen(_register);
      _ready = true;
      _starting = false;
      await refresh();
      return;
    } catch (e) {
      lastError = '$e';
    }
    _starting = false;
  }

  static bool _refreshing = false;

  // تقرير مفصّل عن حالة الاشعارات (للتشخيص)
  static Future<String> diagnose({bool retry = false}) async {
    final b = StringBuffer();
    b.writeln('الجلسة: ${LocalStore.token.isEmpty ? "❌ لا توجد" : "✔ موجودة"}');
    b.writeln('الرقم الشخصي: ${LocalStore.personalNumber.isEmpty ? "❌" : "✔"}');
    b.writeln('تهيئة Firebase: ${_ready ? "✔" : "❌ لم تكتمل"}');
    if (retry) {
      _ready = false;
      _starting = false;
      lastError = '';
      await init();
      b.writeln('أعدنا المحاولة الان');
    }
    try {
      final fm = FirebaseMessaging.instance;
      final st = await fm.getNotificationSettings();
      b.writeln('إذن الإشعارات: ${st.authorizationStatus.name}');
      String? t;
      try {
        t = await fm.getToken();
      } catch (e) {
        b.writeln('خطأ رمز الجهاز: $e');
      }
      b.writeln('رمز الجهاز: ${(t == null || t.isEmpty) ? "❌ لم يصدر" : "✔ ${t.substring(0, 8)}..."}');
      if (t != null && t.isNotEmpty) {
        final ok = await _register(t);
        b.writeln('التسجيل في الخادم: ${ok ? "✔ نجح" : "❌ فشل"}');
      }
    } catch (e) {
      b.writeln('خطأ Firebase: $e');
    }
    if (lastError.isNotEmpty) b.writeln('آخر خطأ: $lastError');
    return b.toString();
  }

  // يسجل رمز الجهاز مع اعادة المحاولة (الشبكة او الجلسة قد لا تكونان جاهزتين
  // لحظة الفتح). يُستدعى عند الفتح وعند العودة من الخلفية.
  static Future<void> refresh() async {
    if (_refreshing) return;
    _refreshing = true;
    try {
      if (!_ready) {
        _refreshing = false;
        return init();
      }
      for (var i = 0; i < 6; i++) {
        String? t;
        try {
          t = await FirebaseMessaging.instance.getToken();
        } catch (e) {
          lastError = '$e';
        }
        if (await _register(t)) break;
        await Future.delayed(Duration(seconds: 3 + i * 4));
      }
    } finally {
      _refreshing = false;
    }
  }

  static Future<bool> _register(String? token) async {
    if (token == null || token.isEmpty) return false;
    final me = LocalStore.personalNumber;
    if (me.isEmpty || LocalStore.token.isEmpty) return false;
    try {
      await ApiClient.rpc('iq_register_device', {'p_token': token});
      lastError = '';
      return true;
    } catch (e) {
      lastError = '$e';
    }
    try {
      await ApiClient.insertRow('devices', {
        'token': token,
        'personal_number': me,
      });
      return true;
    } catch (_) {
      try {
        await ApiClient.updateRows(
          'devices',
          {'token': 'eq.$token'},
          {'personal_number': me},
        );
        return true;
      } catch (_) {}
    }
    return false;
  }
}

class ApiClient {
  // آخر عنوان نجح الاتصال به، يُجرَّب اولا في الطلبات التالية
  static int _preferred = 0;
  static int get preferredIndex => _preferred;

  // فرق الوقت بين ساعة الخادم وساعة هذا الهاتف (من ترويسة Date)
  static Duration _clockOffset = Duration.zero;
  static Duration get clockOffset => _clockOffset;

  // اتصال مشترك يُعاد استعماله بين الطلبات (بدل فتح اتصال آمن جديد لكل طلب).
  // idleTimeout قصير حتى لا يُعاد استعمال اتصال ميت بعد تبدّل الشبكة.
  static final http.Client _http = IOClient(
    HttpClient()
      ..idleTimeout = const Duration(seconds: 4)
      ..connectionTimeout = const Duration(seconds: 8),
  );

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
        final res = await _http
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
  // سؤال "مساعد شلونكم الشخصي": POST /ai على الـ Worker (أداة — ليست جهة اتصال).
  // يرجع {reply, coins_left} او يرمي FormatException برسالة الخادم (مثل no_coins).
  static Future<Map<String, dynamic>> askAssistant(String question) async {
    final errors = <String>[];
    for (final i in _order) {
      final base = kApiBaseUrls[i];
      try {
        final res = await _http
            .post(
              Uri.parse('$base/ai'),
              headers: _headers,
              body: jsonEncode({'question': question}),
            )
            .timeout(const Duration(seconds: 40));
        final body = utf8.decode(res.bodyBytes);
        Object? d;
        try {
          d = jsonDecode(body);
        } catch (_) {
          d = null;
        }
        if (res.statusCode >= 200 && res.statusCode < 300 && d is Map) {
          _preferred = i;
          return Map<String, dynamic>.from(d);
        }
        if (d is Map && d['error'] != null) {
          throw FormatException('${d['error']}');
        }
        errors.add('[$base] HTTP ${res.statusCode}');
      } on FormatException {
        rethrow;
      } catch (e) {
        errors.add('[$base] $e');
      }
    }
    throw Exception(errors.join('\n'));
  }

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

  // قراءة (GET) بسرعة: نبدأ بالعنوان المفضل، فاذا لم يرد خلال 2.5 ثانية نجرب
  // الثاني بالتوازي ونأخذ اول رد ناجح. (القراءة آمنة التكرار، اما الارسال فلا)
  static Future<http.Response> _hedgedGet(
      String table, Map<String, String>? query) async {
    final order = _order;
    final c = Completer<http.Response>();
    final errors = <String>[];
    var pending = 0;
    var next = 0;

    void launchNext() {
      if (next >= order.length) return;
      final i = order[next++];
      pending++;
      () async {
        try {
          final res = await _http
              .get(_uri(kApiBaseUrls[i], table, query), headers: _headers)
              .timeout(const Duration(seconds: 10));
          if (!c.isCompleted) {
            _preferred = i;
            final d = res.headers['date'];
            if (d != null) {
              try {
                _clockOffset =
                    HttpDate.parse(d).difference(DateTime.now().toUtc());
              } catch (_) {}
            }
            c.complete(res);
          }
        } catch (e) {
          errors.add('[${kApiBaseUrls[i]}] $e');
        } finally {
          pending--;
          if (!c.isCompleted) {
            if (next < order.length) {
              launchNext();
            } else if (pending == 0) {
              c.completeError(Exception(errors.join('\n')));
            }
          }
        }
      }();
    }

    launchNext();
    final t = Timer(const Duration(milliseconds: 2500), () {
      if (!c.isCompleted) launchNext();
    });
    try {
      return await c.future;
    } finally {
      t.cancel();
    }
  }

  // يجرب العناوين بالترتيب، وينتقل للتالي فقط عند فشل الشبكة
  static Future<http.Response> _request(
    String method,
    String table,
    Map<String, String>? query, {
    Object? body,
  }) async {
    if (method == 'GET' && _order.length > 1) {
      return _hedgedGet(table, query);
    }
    final errors = <String>[];
    for (final i in _order) {
      final base = kApiBaseUrls[i];
      try {
        final uri = _uri(base, table, query);
        final Future<http.Response> req;
        if (method == 'GET') {
          req = _http.get(uri, headers: _headers);
        } else if (method == 'POST') {
          req = _http.post(uri, headers: _headers, body: jsonEncode(body));
        } else {
          // return=minimal: التعديل لا يطلب ارجاع الصف كاملا (الاعمدة الحساسة
          // مثل is_admin غير مسموحة للقراءة، وطلب الصف كاملا كان يرفض النبضة)
          req = _http.patch(
            uri,
            headers: {..._headers, 'Prefer': 'return=minimal'},
            body: jsonEncode(body),
          );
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
    // 409 = المعرّف client_id موجود: الرسالة وصلت من محاولة سابقة، لا نكررها
    if (res.statusCode == 409 && body is Map && body['client_id'] != null) {
      return [];
    }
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

  // حذف صفوف بشرط (DELETE). مسار احتياطي — يتطلب سياسة RLS تسمح بالحذف
  static Future<void> deleteRows(String table, Map<String, String> query) async {
    final errors = <String>[];
    for (final i in _order) {
      try {
        final res = await _http
            .delete(_uri(kApiBaseUrls[i], table, query), headers: _headers)
            .timeout(const Duration(seconds: 10));
        _preferred = i;
        if (res.statusCode < 200 || res.statusCode >= 300) {
          throw Exception('HTTP ${res.statusCode}: ${res.body}');
        }
        return;
      } catch (e) {
        errors.add('[${kApiBaseUrls[i]}] $e');
      }
    }
    throw Exception(errors.join('\n'));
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
                if (LocalStore.token.isNotEmpty) 'x-iq-token': LocalStore.token,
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
                  if (LocalStore.token.isNotEmpty)
                    'x-iq-token': LocalStore.token,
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

  // حذف ملف من Storage. path = "المخزن/الاسم" او اسم فقط (يعني iq-images)
  static Future<void> deleteStorageFile(String path) async {
    final full = path.startsWith('iq-files/') || path.startsWith('iq-images/')
        ? path
        : 'iq-images/$path';
    for (final i in _order) {
      try {
        final res = await http
            .delete(
              Uri.parse('${kApiBaseUrls[i]}/storage/v1/object/$full'),
              headers: {
                'apikey': kApiAnonKey,
                'Authorization': 'Bearer $kApiAnonKey',
                if (LocalStore.token.isNotEmpty) 'x-iq-token': LocalStore.token,
              },
            )
            .timeout(const Duration(seconds: 15));
        if (res.statusCode < 500) return;
      } catch (_) {}
    }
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

// هل الصديق متصل الان: متصل فقط اذا آخر ظهور له خلال 10 ثوان
bool presenceOnline(Map? p) {
  if (p == null) return false;
  if (p['is_online'] != true) return false;
  final ls = DateTime.tryParse((p['last_seen'] ?? '').toString());
  if (ls == null) return false;
  final now = DateTime.now().toUtc().add(ApiClient.clockOffset);
  return now.difference(ls.toUtc()).inSeconds < kOfflineAfterSeconds;
}

// يرسل نبضة كل 5 ثوانٍ وانت داخل التطبيق، ويوقفها عند الخروج منه
// نشاط المستخدم: اذا لم يلمس الشاشة دقيقتين (ولا توجد محادثة مفتوحة) يُعتبر "خاملا":
// تتوقف الطلبات الدورية ويظهر غير متصل للاخرين حتى يلمس الشاشة من جديد.
// الاشعارات لا تتأثر لأنها تصل من الخادم مباشرة.
class Activity {
  static DateTime _last = DateTime.now();
  static final ValueNotifier<bool> idle = ValueNotifier<bool>(false);
  static int chatOpen = 0; // عدد شاشات المحادثة المفتوحة
  static const Duration idleAfter = Duration(seconds: 120);
  static Timer? _t;

  static void start() {
    _t ??= Timer.periodic(const Duration(seconds: 10), (_) {
      if (!idle.value &&
          chatOpen == 0 &&
          DateTime.now().difference(_last) > idleAfter) {
        idle.value = true;
      }
    });
  }

  static void touch() {
    _last = DateTime.now();
    if (idle.value) idle.value = false;
  }
}

class Presence with WidgetsBindingObserver {
  static final Presence _i = Presence._();
  Presence._();

  Timer? _t;
  bool _started = false;

  static void start() {
    if (_i._started) return;
    _i._started = true;
    WidgetsBinding.instance.addObserver(_i);
    Activity.start();
    Activity.idle.addListener(_i._onIdle);
    _i._beat();
    _i._run();
  }

  // خمول: نعلن "غير متصل" مرة واحدة ونوقف النبضات، وعند اللمس نعود فورا
  void _onIdle() {
    if (Activity.idle.value) {
      _t?.cancel();
      _beat(online: false);
    } else {
      _beat();
      _run();
    }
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
      final wasIdle = Activity.idle.value;
      Activity.touch(); // العودة للتطبيق تُعدّ نشاطا
      if (!wasIdle) {
        _beat();
        _run();
      }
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

  static DateTime _lastPing = DateTime.fromMillisecondsSinceEpoch(0);

  static Future<void> ping() async {
    // لا نكرر الصوت اذا اكتشفت اكثر من شاشة الرسالة نفسها في نفس اللحظة
    final now = DateTime.now();
    if (now.difference(_lastPing).inMilliseconds < 1500) return;
    _lastPing = now;
    try {
      await Vibration.vibrate(duration: 300);
    } catch (_) {
      try {
        await HapticFeedback.vibrate();
      } catch (_) {}
    }
    try {
      _wav ??= _makeWav();
      // مشغّل جديد لكل تنبيه يُغلق بعد انتهائه. نستعمل مجرى الوسائط الافتراضي
      // (نفس مجرى اصوات الالعاب التي تعمل عندك) كما كان قبل التحديث الاخير.
      final p = AudioPlayer();
      p.onPlayerComplete.listen((_) => p.dispose());
      Future.delayed(const Duration(seconds: 5), () {
        try {
          p.dispose();
        } catch (_) {}
      });
      await p.play(BytesSource(_wav!), volume: 1.0);
    } catch (_) {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }
  }
}

class LocalStore {
  static String name = '';
  static String personalNumber = '';
  static String token = '';
  static String status = '';
  static String photoPath = '';
  static String photoName = '';
  static String photoSyncedPath = '';
  static List contacts = [];
  static List messages = [];

  // رمز الجلسة يُحفظ في تخزين مشفّر (Android Keystore) بدل التخزين العادي
  static const FlutterSecureStorage _secure = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static String _savedToken = '\u0000'; // آخر قيمة حُفظت (لتجنب الكتابة المتكررة)

  // true اذا حُفظ في التخزين المشفّر
  static Future<bool> _saveToken() async {
    if (token == _savedToken) return true;
    try {
      if (token.isEmpty) {
        await _secure.delete(key: 'iqToken');
      } else {
        await _secure.write(key: 'iqToken', value: token);
      }
      _savedToken = token;
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> clearSecure() async {
    try {
      await _secure.deleteAll();
    } catch (_) {}
    _savedToken = '\u0000';
  }

  static Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setString('name', name);
    await p.setString('personalNumber', personalNumber);
    if (await _saveToken()) {
      await p.remove('iqToken');
    } else if (token.isNotEmpty) {
      // تعذر التخزين المشفّر على هذا الجهاز: لا نُخرج المستخدم، نحتفظ به عاديا
      await p.setString('iqToken', token);
    } else {
      await p.remove('iqToken');
    }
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
    personalNumber = p.getString('personalNumber') ?? '';
    var migrated = false;
    var t = '';
    try {
      t = await _secure.read(key: 'iqToken') ?? '';
    } catch (_) {
      t = '';
    }
    if (t.isNotEmpty) {
      _savedToken = t;
    } else {
      // نسخ قديمة كانت تحفظ الرمز في التخزين العادي: ننقله للتخزين المشفّر
      final legacy = p.getString('iqToken') ?? '';
      if (legacy.isNotEmpty) {
        t = legacy;
        migrated = true;
      }
    }
    token = t;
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
    if (migrated) await save();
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
    '😺', '😸', '😹', '😻', '😼', '😽', '🙀', '😿', '😾', '🙈', '🙉', '🙊',
    '💋', '💌', '💭', '💬', '🗯️', 
  ]),
  EmojiTab('👋 أيدي', [
    '👋', '🤚', '🖐️', '✋', '🖖', '👌', '✌️', '🤞', '🤟', '🤘', '🤙', '👈',
    '👉', '👆', '👇', '☝️', '👍', '👎', '✊', '👊', '🤛', '🤜', '👏', '🙌',
    '👐', '🤲', '🤝', '🙏', '✍️', '💅', '🤳', '💪', '👀', '👁️', '👅', '👄',
    '🧠', '👑', '🎩', '👓', '🕶️', '💍', '👔', '👗',
    '🙋', '🙆', '🙅', '🤷', '🤦', '💁', '🙇', '🚶', '🏃', '💃', '🕺', '👯',
    '👨', '👩', '👴', '👵', '👶', '👦', '👧', '🧒', '🎅', '👼', '🦷', '🦴',
    '👣', 
  ]),
  EmojiTab('❤️ قلوب', [
    '❤️', '🧡', '💛', '💚', '💙', '💜', '🖤', '🤍', '🤎', '💔', '❣️', '💕',
    '💞', '💓', '💗', '💖', '💘', '💝', '💟', '✨', '⭐', '🌟', '💫', '🔥',
    '💥', '💯', '✅', '❌', '❗', '❓', '💢', '💤', '🎵', '🎶', '🔔', '🧿',
    '☪️', '🌙', '☮️', '♾️',
    '💌', '💠', '🔱', '⚜️', '🔰', '♻️', '✔️', '➕', '➖', '➗', '✖️', '‼️',
    '⁉️', '🆗', '🆒', '🆕', '🆓', '🔝', '🔜', '🔙', '💲', '™️', '©️', '®️',
  ]),
  EmojiTab('🍽️ طعام', [
    '☕', '🍵', '🥛', '🍞', '🥐', '🥖', '🧀', '🍳', '🥞', '🥓', '🥩', '🍗',
    '🍖', '🌭', '🍔', '🍟', '🍕', '🥪', '🌮', '🌯', '🥗', '🍝', '🍜', '🍲',
    '🍛', '🍣', '🍚', '🍤', '🍢', '🥙', '🍎', '🍉', '🍇', '🍓', '🍒', '🍑',
    '🍍', '🥭', '🍌', '🍊', '🍋', '🥥', '🥑', '🍅', '🥕', '🌽', '🌶️', '🥔',
    '🍯', '🍰', '🎂', '🍪', '🍫', '🍬', '🍦', '🍩', '🍿', '🥤', '🍽️',
    '🍘', '🍙', '🍱', '🍥', '🥟', '🍡', '🍧', '🍨', '🍭', '🍮', '🥧', '🧁',
    '🥜', '🌰', '🍠', '🥦', '🥬', '🥒', '🍆', '🥨', '🥯', '🍐', '🍈', '🍏',
    '🍄', '🍷', '🧃', '🍼', '🍴', '🥄', '🔪',
  ]),
  EmojiTab('🐪 طبيعة', [
    '🐶', '🐱', '🐭', '🐹', '🐰', '🦊', '🐻', '🐼', '🦁', '🐯', '🐮', '🐷',
    '🐸', '🐵', '🐔', '🐧', '🐦', '🦅', '🦉', '🦇', '🐴', '🦄', '🐝', '🦋',
    '🐢', '🐍', '🐬', '🐳', '🐟', '🐙', '🦀', '🐪', '🐫', '🦒', '🐘', '🌴',
    '🌳', '🌵', '🌹', '🌺', '🌻', '🌼', '🌷', '🍀', '🌍', '🌙', '☀️', '🌈',
    '☁️', '🌧️', '⛈️', '❄️', '🌊',
    '🐑', '🐐', '🐓', '🦃', '🦆', '🐺', '🐗', '🦓', '🦌', '🐂', '🐃', '🐄',
    '🐎', '🐖', '🐏', '🐕', '🐩', '🐈', '🐇', '🐿️', '🦔', '🦎', '🐊', '🐠',
    '🐡', '🦈', '🐌', '🐛', '🐜', '🕷️', '🦂', '🦢', '🦚', '🦜', '🌸', '💐',
    '🌾', '🍃', '🍂', '🍁', '🌲', '🌱', '🌿', '☘️', '⛅', '⛄', '⚡', '🌤️',
    '🌪️', '🌫️', '🌋', '⛰️', '🏔️', '🏜️', '🏝️', '🏖️', '🌌', '🌠',
  ]),
  EmojiTab('⚽ نشاط', [
    '⚽', '🏀', '🏈', '🎾', '🏐', '🏉', '🎱', '🏓', '🥊', '🏹', '🎯', '🎮',
    '🕹️', '🎲', '🧩', '🎨', '🎬', '🎤', '🎧', '🎸', '🎹', '🥁', '🏆', '🥇',
    '🥈', '🥉', '🏅', '🎉', '🎊', '🎁', '🎈', '🎂',
    '🏊', '🚴', '🏋️', '🤸', '⛹️', '🎳', '🏏', '🏑', '🥅', '⛳', '🎣', '🛹',
    '🎿', '🏄', '🧗', '🎭', '🎪', '🎷', '🎺', '🎻', '🎼', '🎰', '🎠', '🎡',
    '🎢', '🎆', '🎇', '🧨', '🏁', '🚩', '🎖️', '🎫', '🎟️', '🏵️',
  ]),
  EmojiTab('🚗 أشياء', [
    '🚗', '🚕', '🚌', '✈️', '🚀', '🚢', '⛵', '🏠', '🏢', '🕌', '🕋', '⛪',
    '🏰', '🗼', '🌉', '🌅', '🌄', '📱', '💻', '⌚', '📷', '🔦', '💡', '📚',
    '✏️', '📌', '📍', '🔑', '💰', '💳', '💎', '🎒', '🧳', '☂️',
    '🚓', '🚑', '🚒', '🚚', '🚜', '🏍️', '🚲', '🛵', '🚁', '🛩️', '🚂', '🚇',
    '⛽', '🚦', '🏥', '🏫', '🏪', '🏨', '🕍', '⛲', '🌃', '🌆', '🌇', '🖥️',
    '🖨️', '📞', '☎️', '📺', '📻', '🔋', '🔌', '🔧', '🔨', '⚙️', '🔒', '🔓',
    '🧲', '💊', '📦', '📧', '📅', '📝', '📖', '📰', '🗞️', '📈', '📉', '⏰',
    '⌛', '🕐', '🧭', '🪑', '🛏️', '🚪', '🧹', '🧺', '🛒',
  ]),
  EmojiTab('🕌 مناسبات', [
    '🕌', '🕋', '🌙', '⭐', '🤲', '📿', '🧿', '🕯️', '🎆', '🎇', '🎉', '🎊',
    '🎁', '🎈', '💐', '🌹', '🍬', '🍫', '☕', '🍵', '🍯', '🍰', '🎂', '🥳',
    '👰', '🤵', '💍', '💒', '👶', '🎓', '🏆', '🥇', '🎖️', '🏅', '🚗', '✈️',
    '🏠', '🛏️', '🕊️', '🖤', '🥀', '🏺', '🐪', '🌴', '🌾', '🛶', '🌉', '🏛️',
  ]),
  EmojiTab('🇮🇶 أعلام', [
    '🇮🇶', '🇸🇦', '🇰🇼', '🇦🇪', '🇶🇦', '🇧🇭', '🇴🇲', '🇯🇴', '🇱🇧', '🇸🇾',
    '🇪🇬', '🇲🇦', '🇩🇿', '🇹🇳', '🇱🇾', '🇸🇩', '🇾🇪', '🇵🇸', '🇹🇷', '🇮🇷',
    '🏺', '🌴', '🕌', '🌙', '🐪', '☕', '🍵', '🧿', '🌉', '🛶',
    '🇺🇸', '🇬🇧', '🇫🇷', '🇩🇪', '🇪🇸', '🇮🇹', '🇧🇷', '🇦🇷', '🇵🇹', '🇳🇱', '🇯🇵', '🇰🇷',
    '🇨🇳', '🇮🇳', '🇵🇰', '🇷🇺', '🇨🇦', '🇦🇺', '🇲🇽', '🇸🇪', '🇬🇷', '🇦🇿', '🇦🇫', '🇸🇴',
    '🇩🇯', '🇲🇷', '🇰🇲', '🇪🇺', '🏴', '🏳️', '🏁',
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
  // ===== ملصقات عراقية اضافية =====
  IqSticker('شلونكم؟', '👋', Color(0xFF1565C0)),
  IqSticker('شخبارك؟', '🤝', Color(0xFF00838F)),
  IqSticker('صباح النور', '🌞', Color(0xFFF9A825)),
  IqSticker('مساء الخير', '🌆', Color(0xFFEF6C00)),
  IqSticker('مساء النور', '🌇', Color(0xFF6A1B9A)),
  IqSticker('الله يعافيك', '💚', Color(0xFF2E7D32)),
  IqSticker('ما قصرت وياي', '🙏', Color(0xFF37474F)),
  IqSticker('عيوني', '😍', Color(0xFFD81B60)),
  IqSticker('روحي', '💖', Color(0xFFC2185B)),
  IqSticker('يا روحي', '💕', Color(0xFFAD1457)),
  IqSticker('اني اخوك', '🤝', Color(0xFF283593)),
  IqSticker('ابشر', '🙋', Color(0xFF00695C)),
  IqSticker('تأمر امر', '🎖️', Color(0xFFB8860B)),
  IqSticker('على راسي', '🙇', Color(0xFF4E342E)),
  IqSticker('تكرم عينك', '👏', Color(0xFF2E7D32)),
  IqSticker('جان زين', '😮', Color(0xFFE65100)),
  IqSticker('شنو هالحلو', '😍', Color(0xFFE91E63)),
  IqSticker('هسه اجي', '⏰', Color(0xFF1565C0)),
  IqSticker('دقيقة وراجع', '⏱️', Color(0xFF6A1B9A)),
  IqSticker('خلصت', '🏁', Color(0xFF37474F)),
  IqSticker('ماشي الحال', '👌', Color(0xFF00897B)),
  IqSticker('عاش البطل', '🏅', Color(0xFFB8860B)),
  IqSticker('يا الله', '🙏', Color(0xFF1B3A8F)),
  IqSticker('استغفر الله', '🤲', Color(0xFF004D40)),
  IqSticker('سبحان الله', '✨', Color(0xFF0277BD)),
  IqSticker('الحمد لله', '🌙', Color(0xFF1A237E)),
  IqSticker('بالتوفيق', '🍀', Color(0xFF2E7D32)),
  IqSticker('ربي يوفقك', '🤲', Color(0xFF00695C)),
  IqSticker('الف مبروك', '🎉', Color(0xFF8E24AA)),
  IqSticker('مبروك النجاح', '🎓', Color(0xFF1565C0)),
  IqSticker('مبروك الخطوبة', '💍', Color(0xFFC2185B)),
  IqSticker('مبروك المولود', '👶', Color(0xFF0097A7)),
  IqSticker('الله يرحمه', '🕊️', Color(0xFF455A64)),
  IqSticker('عظم الله اجركم', '🖤', Color(0xFF263238)),
  IqSticker('شفاك الله', '💐', Color(0xFF2E7D32)),
  IqSticker('سلامات', '🌹', Color(0xFFD81B60)),
  IqSticker('الحمد لله على السلامة', '🏠', Color(0xFF00796B)),
  IqSticker('نورت', '💡', Color(0xFFF9A825)),
  IqSticker('بيتنا بيتك', '🏠', Color(0xFF6D4C41)),
  IqSticker('اهلا بالغالي', '🌟', Color(0xFFB8860B)),
  IqSticker('حللت اهلا', '🤗', Color(0xFFEF6C00)),
  IqSticker('وينك غايب', '🔍', Color(0xFF283593)),
  IqSticker('تعبان', '😴', Color(0xFF546E7A)),
  IqSticker('نعسان', '🥱', Color(0xFF5E35B1)),
  IqSticker('جوعان', '🍔', Color(0xFFD84315)),
  IqSticker('زهكان', '😒', Color(0xFF607D8B)),
  IqSticker('خوش اكلة', '😋', Color(0xFFE65100)),
  IqSticker('عفية عليك', '💪', Color(0xFF6A1B9A)),
  IqSticker('لا والله', '😳', Color(0xFFC62828)),
  IqSticker('صدك؟', '🤔', Color(0xFF1565C0)),
  IqSticker('دوختني', '😵', Color(0xFF7B1FA2)),
  IqSticker('حظ سعيد', '🍀', Color(0xFF2E7D32)),
  IqSticker('ليلة سعيدة', '🌌', Color(0xFF1A237E)),
  IqSticker('احلام سعيدة', '💤', Color(0xFF3949AB)),
  IqSticker('نوم العوافي', '😴', Color(0xFF37474F)),
  IqSticker('يوم جميل', '🌤️', Color(0xFF0288D1)),
  IqSticker('جمعة مباركة', '🕌', Color(0xFF00695C)),
  IqSticker('عيد سعيد', '🎊', Color(0xFFEF6C00)),
  IqSticker('شناشيل بغداد', '🏠', Color(0xFF8D6E63)),
  IqSticker('الموصل', '🏛️', Color(0xFF4E342E)),
  IqSticker('اربيل', '🏰', Color(0xFFB8860B)),
  IqSticker('النجف', '🕌', Color(0xFF004D40)),
  IqSticker('السليمانية', '⛰️', Color(0xFF2E7D32)),
  IqSticker('كركوك', '🌅', Color(0xFFE65100)),
  IqSticker('ميسان', '🛶', Color(0xFF00838F)),
  IqSticker('الناصرية', '🏺', Color(0xFF8D6E63)),
  IqSticker('دهوك', '🏔️', Color(0xFF37474F)),
  IqSticker('دولمة', '🥬', Color(0xFF2E7D32)),
  IqSticker('تشريب', '🍲', Color(0xFFBF360C)),
  IqSticker('برياني', '🍛', Color(0xFFE65100)),
  IqSticker('كليچة', '🍪', Color(0xFF8D6E63)),
  IqSticker('قيمر وعسل', '🍯', Color(0xFFB8860B)),
  IqSticker('فلافل وعمبة', '🥙', Color(0xFFEF6C00)),
  IqSticker('هدف!', '⚽', Color(0xFF2E7D32)),
  IqSticker('فوز عراقي', '🏆', Color(0xFFB8860B)),
  IqSticker('يلا نلعب', '🎮', Color(0xFF6A1B9A)),
  IqSticker('تحداك', '🎲', Color(0xFF1565C0)),
  IqSticker('انت الاحسن', '🥇', Color(0xFFB8860B)),
];

IqSticker? findSticker(String text) {
  for (final s in kStickers) {
    if (s.text == text) return s;
  }
  return null;
}

// ملصق عراقي بلا خلفية ولا فقاعة: رمز كبير + نص بتدرج لوني خاص بكل ملصق،
// بحد داكن رفيع وظل ناعم، وزخرفة ماسية صغيرة حوله ليظهر واضحاً فوق أي خلفية.
Widget stickerCard(IqSticker s) {
  final light = shadeColor(s.color, 0.22);
  final dark = shadeColor(s.color, -0.22);
  Widget diamond() => Transform.rotate(
        angle: pi / 4,
        child: Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            gradient: LinearGradient(colors: [kGoldLight, s.color]),
          ),
        ),
      );
  return SizedBox(
    width: 140,
    height: 120,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          s.emoji,
          style: const TextStyle(
            fontSize: 44,
            shadows: [
              Shadow(color: Color(0x55000000), blurRadius: 8, offset: Offset(0, 4)),
            ],
          ),
        ),
        const SizedBox(height: 4),
        diamond(),
        const SizedBox(height: 4),
        Stack(
          alignment: Alignment.center,
          children: [
            // حد داكن رفيع حول النص (نسخ مزاحة بالاتجاهات الاربعة)، خارج
            // التدرج اللوني حتى يبقى الحد غامقاً ولا يتلون بالتدرج
            for (final o in const [
              Offset(-1, 0), Offset(1, 0), Offset(0, -1), Offset(0, 1),
            ])
              Transform.translate(
                offset: o,
                child: Text(
                  s.text,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.elMessiri(
                    color: Colors.black.withOpacity(0.55),
                    fontSize: 15.5,
                    fontWeight: FontWeight.w900,
                    height: 1.15,
                  ),
                ),
              ),
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [light, s.color, dark],
              ).createShader(r),
              child: Text(
                s.text,
                maxLines: 2,
                textAlign: TextAlign.center,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.elMessiri(
                  color: Colors.white,
                  fontSize: 15.5,
                  fontWeight: FontWeight.w900,
                  height: 1.15,
                  shadows: const [
                    Shadow(color: Color(0x44000000), blurRadius: 3, offset: Offset(0, 1)),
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

// عنوان التطبيق الفاخر: خط ثلث/رقعة بتدرج ذهبي مع حد داكن وشارة IQ
class LuxuryTitle extends StatelessWidget {
  final double size;
  const LuxuryTitle({super.key, this.size = 48});

  @override
  Widget build(BuildContext context) {
    final base = GoogleFonts.arefRuqaa(
      fontSize: size,
      fontWeight: FontWeight.bold,
      height: 1.25,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Stack(
          alignment: Alignment.center,
          children: [
            Text(
              'شلونكم چات',
              style: base.copyWith(
                foreground: Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = size * 0.07
                  ..strokeJoin = StrokeJoin.round
                  ..color = const Color(0xFF3B2600),
              ),
            ),
            ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Color(0xFFFFF6D6),
                  Color(0xFFF3D98B),
                  Color(0xFFD9A62E),
                  Color(0xFFF3D98B),
                ],
                stops: [0.0, 0.4, 0.75, 1.0],
              ).createShader(r),
              child: Text(
                'شلونكم چات',
                style: base.copyWith(color: Colors.white),
              ),
            ),
          ],
        ),
        SizedBox(height: size * 0.04),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: size * 0.9,
              height: 1.4,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0x00F3D98B), Color(0xFFF3D98B)],
                ),
              ),
            ),
            Container(
              margin: EdgeInsets.symmetric(horizontal: size * 0.2),
              padding: EdgeInsets.symmetric(
                horizontal: size * 0.28,
                vertical: size * 0.03,
              ),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFF3D98B), width: 1.3),
                borderRadius: BorderRadius.circular(size * 0.3),
              ),
              child: Text(
                'IQ',
                style: GoogleFonts.cinzel(
                  fontSize: size * 0.4,
                  fontWeight: FontWeight.bold,
                  letterSpacing: size * 0.12,
                  color: const Color(0xFFF3D98B),
                ),
              ),
            ),
            Container(
              width: size * 0.9,
              height: 1.4,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0xFFF3D98B), Color(0x00F3D98B)],
                ),
              ),
            ),
          ],
        ),
      ],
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
        scaffoldBackgroundColor: const Color(0xFFF6F7FB),
        textTheme: GoogleFonts.almaraiTextTheme(),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: IqPageTransitions(),
            TargetPlatform.iOS: IqPageTransitions(),
          },
        ),
        appBarTheme: AppBarTheme(
          titleTextStyle: GoogleFonts.elMessiri(
            fontSize: 23,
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
          contentTextStyle: GoogleFonts.almarai(color: Colors.white, fontSize: 14),
        ),
        useMaterial3: true,
      ),
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => Activity.touch(),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: child!,
        ),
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
    final has = await LocalStore.load();
    if (!mounted) return;
    if (has) {
      // نفتح التطبيق فورا ونجدد الجلسة بالخلفية: الانتظار هنا كان يؤخر الفتح
      // عدة ثوانٍ عند بطء الشبكة. اذا رفض الخادم الجلسة صراحة نرجع لشاشة الدخول.
      final nav = Navigator.of(context);
      nav.pushReplacement(
        MaterialPageRoute(builder: (_) => const Screen4Contacts()),
      );
      ApiClient.renewSession().then((ok) async {
        if (ok) return;
        LocalStore.token = '';
        await LocalStore.save();
        nav.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const Screen1Register()),
          (route) => false,
        );
      }).catchError((_) {});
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
                    const LuxuryTitle(size: 54),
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
      String? devId;
      try {
        devId = await const AndroidId().getId();
      } catch (_) {
        devId = null;
      }
      final r = await ApiClient.rpc('iq_enter', {
        'p_name': name,
        'p_pass': pass,
        if (devId != null && devId.isNotEmpty) 'p_device': devId,
      });
      final m = r as Map;
      if (m['error'] != null) {
        throw FormatException('${m['error']}');
      }
      final pn = '${m['personal_number']}';
      final tk = '${m['token'] ?? ''}';
      final created = m['created'] == true;
      final rk = '${m['recovery_key'] ?? ''}';
      if (tk.isEmpty) {
        throw const FormatException('no_token');
      }
      LocalStore.name = name;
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
              ? Screen2PersonalNumber(number: pn, recoveryKey: rk)
              : const Screen4Contacts(),
        ),
      );
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _msg = e.message == 'wrong_password'
            ? 'كلمة المرور غير صحيحة لهذا الاسم'
            : e.message == 'too_many_attempts'
                ? 'محاولات خاطئة كثيرة، انتظر 10 دقائق ثم حاول مرة اخرى'
                : e.message == 'device_limit'
                    ? 'وصل هذا الهاتف الى الحد الاقصى من الحسابات الجديدة (3)'
                    : e.message == 'account_banned'
                    ? 'هذا الحساب محظور، تواصل مع الدعم'
                    : e.message == 'reserved_name'
                        ? 'هذا الاسم محجوز للإدارة، اختر اسما اخر'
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
                            const LuxuryTitle(size: 44),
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
                  TextButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => RecoverScreen(name: _name.text.trim()),
                      ),
                    ),
                    child: const Text('نسيت كلمة السر؟ استرجع حسابك بمفتاح الاسترداد'),
                  ),
                  TextButton.icon(
                    onPressed: () => launchUrl(Uri.parse(kPrivacyUrl),
                        mode: LaunchMode.externalApplication),
                    icon: const Icon(Icons.privacy_tip,
                        size: 18, color: kRoyal),
                    label: const Text(
                      'سياسة الخصوصية',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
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
  final String recoveryKey;
  const Screen2PersonalNumber({
    super.key,
    required this.number,
    this.recoveryKey = '',
  });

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
                  if (recoveryKey.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    RecoveryKeyBox(keyText: recoveryKey),
                  ],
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

// عرض مفتاح الاسترداد مع زر نسخ (يظهر مرة واحدة)
class RecoveryKeyBox extends StatelessWidget {
  final String keyText;
  const RecoveryKeyBox({super.key, required this.keyText});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E6),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kGold, width: 1.5),
      ),
      child: Column(
        children: [
          const Text(
            'مفتاح الاسترداد',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: kRoyal,
            ),
          ),
          const SizedBox(height: 6),
          SelectableText(
            keyText,
            textDirection: TextDirection.ltr,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.bold,
              letterSpacing: 2,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'يظهر مرة واحدة فقط. احفظه (صورة شاشة او ورقة): بدونه لا يمكن '
            'استرجاع حسابك اذا نسيت كلمة السر.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Colors.black54, height: 1.5),
          ),
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: keyText));
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('تم نسخ المفتاح')),
              );
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('نسخ'),
          ),
        ],
      ),
    );
  }
}

// استعادة الحساب بمفتاح الاسترداد وتعيين كلمة سر جديدة
class RecoverScreen extends StatefulWidget {
  final String name;
  const RecoverScreen({super.key, this.name = ''});

  @override
  State<RecoverScreen> createState() => _RecoverScreenState();
}

class _RecoverScreenState extends State<RecoverScreen> {
  late final TextEditingController _name =
      TextEditingController(text: widget.name);
  final TextEditingController _key = TextEditingController();
  final TextEditingController _pass = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String _msg = '';
  String _newKey = '';

  @override
  void dispose() {
    _name.dispose();
    _key.dispose();
    _pass.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    final key = _key.text.trim();
    final pass = _pass.text.trim();
    if (name.isEmpty || key.isEmpty) {
      setState(() => _msg = 'اكتب اسمك ومفتاح الاسترداد');
      return;
    }
    if (!isStrongPassword(pass)) {
      setState(() => _msg =
          'كلمة المرور الجديدة ضعيفة: 8 احرف مع حرف كبير ورقم وحرف خاص');
      return;
    }
    setState(() {
      _loading = true;
      _msg = '';
    });
    try {
      LocalStore.token = '';
      final r = await ApiClient.rpc('iq_recover', {
        'p_name': name,
        'p_key': key,
        'p_new_pass': pass,
      });
      final m = r as Map;
      if (m['error'] != null) throw FormatException('${m['error']}');
      final tk = '${m['token'] ?? ''}';
      if (tk.isEmpty) throw const FormatException('no_token');
      LocalStore.name = name;
      LocalStore.personalNumber = '${m['personal_number']}';
      LocalStore.token = tk;
      LocalStore.status = '${m['status'] ?? ''}';
      await LocalStore.save();
      if (!mounted) return;
      setState(() {
        _loading = false;
        _newKey = '${m['recovery_key'] ?? ''}';
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _msg = e.message == 'wrong_key'
            ? 'الاسم او مفتاح الاسترداد غير صحيح'
            : e.message == 'too_many_attempts'
                ? 'محاولات خاطئة كثيرة، انتظر 10 دقائق ثم حاول مرة اخرى'
                : e.message == 'account_banned'
                    ? 'هذا الحساب محظور، تواصل مع الدعم'
                    : 'تعذر الاسترجاع: ${e.message}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _msg = 'تعذر الاتصال بالخادم، تحقق من الانترنت وحاول لاحقا.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(title: const Text('استعادة الحساب')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 30),
        children: _newKey.isNotEmpty
            ? [
                const Text(
                  'تم استرجاع حسابك وتعيين كلمة السر الجديدة.\n'
                  'هذا مفتاح الاسترداد الجديد (المفتاح القديم لم يعد يعمل):',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 15, height: 1.6),
                ),
                const SizedBox(height: 14),
                RecoveryKeyBox(keyText: _newKey),
                const SizedBox(height: 24),
                GradientButton(
                  label: 'متابعة',
                  onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                    MaterialPageRoute(builder: (_) => const Screen4Contacts()),
                    (route) => false,
                  ),
                ),
              ]
            : [
                const Text(
                  'اكتب اسمك ومفتاح الاسترداد الذي ظهر لك عند التسجيل، '
                  'ثم اختر كلمة سر جديدة.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, height: 1.6),
                ),
                const SizedBox(height: 16),
                iqLabel('اسم المستخدم'),
                TextField(
                  controller: _name,
                  decoration: iqInput('اسمك المسجّل'),
                ),
                const SizedBox(height: 16),
                iqLabel('مفتاح الاسترداد'),
                TextField(
                  controller: _key,
                  textDirection: TextDirection.ltr,
                  textCapitalization: TextCapitalization.characters,
                  decoration: iqInput('XXXX-XXXX-XXXX-XXXX'),
                ),
                const SizedBox(height: 16),
                iqLabel('كلمة السر الجديدة'),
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
                const SizedBox(height: 22),
                GradientButton(
                  label: 'استرجاع الحساب',
                  loading: _loading,
                  onPressed: _loading ? null : _submit,
                ),
                const SizedBox(height: 10),
                if (_msg.isNotEmpty)
                  Text(
                    _msg,
                    style: const TextStyle(color: Colors.red),
                    textAlign: TextAlign.center,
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
    var reserved = false;
    try {
      await ApiClient.updateRows(
        'profiles',
        {'personal_number': 'eq.${LocalStore.personalNumber}'},
        body,
      );
    } catch (e) {
      ok = false;
      reserved = '$e'.contains('reserved_name');
    }
    if (widget.edit && !ok) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(reserved
              ? 'هذا الاسم محجوز للإدارة، اختر اسما اخر'
              : 'تعذر الحفظ، تحقق من الاتصال بالانترنت'),
        ),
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
                if (widget.edit) ...[
                  const SizedBox(height: 16),
                  GoldCard(
                    padding: EdgeInsets.zero,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Column(
                        children: [
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            decoration: const BoxDecoration(gradient: kHeaderGradient),
                            child: const Text(
                              'كود QR الخاص بي',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: kGoldLight,
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'شلونكم چات-IQ',
                            style: TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                              color: kRoyal,
                            ),
                          ),
                          const SizedBox(height: 10),
                          QrImageView(
                            data:
                                'شلونكم چات-IQ | الرقم الشخصي: ${LocalStore.personalNumber}',
                            size: 180,
                            backgroundColor: Colors.white,
                          ),
                          const SizedBox(height: 12),
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFEDED),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.red, width: 1.5),
                            ),
                            child: Column(
                              children: [
                                const Text(
                                  'الرقم الشخصي',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.red,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  LocalStore.personalNumber,
                                  style: const TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.red,
                                    letterSpacing: 4,
                                  ),
                                  textDirection: TextDirection.ltr,
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(text: LocalStore.personalNumber),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('تم نسخ الرقم الشخصي')),
                              );
                            },
                            icon: const Icon(Icons.copy, size: 18),
                            label: const Text('نسخ الرقم الشخصي'),
                          ),
                          const SizedBox(height: 6),
                        ],
                      ),
                    ),
                  ),
                ],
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
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cw = widget.width == null
        ? 1600
        : (widget.width! * dpr).round().clamp(96, 1600);
    return Image.network(
      ApiClient.imageUrl(widget.name, idx),
      key: ValueKey('${widget.name}_$idx'),
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      cacheWidth: cw,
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
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  List _contacts = [];
  List _groups = [];
  bool _loading = true;
  bool _groupsLoaded = false;
  bool _inChat = false;
  bool _busy = false;
  int _prevUnread = -1;
  Timer? _timer;
  Timer? _inviteTimer;
  Timer? _watchTimer;
  bool _watchBusy = false;
  int _lastMsgId = -1;
  bool _inviteBusy = false;
  bool _bg = false; // التطبيق في الخلفية: لا نسأل الخادم
  final Set<String> _seenInvites = {};
  late final TabController _tab;

  @override
  void initState() {
    super.initState();
    _tab = TabController(length: 4, vsync: this);
    _tab.addListener(() {
      if (mounted) setState(() {});
    });
    Presence.start();
    ProfilePhoto.sync();
    // تأخير تهيئة الاشعارات (Firebase) حتى تستقر الشاشة الاولى ولا تتزاحم مع الطلبات
    Future.delayed(const Duration(seconds: 3), Push.init);
    WidgetsBinding.instance.addObserver(this);
    // اذا توفرت نسخة محفوظة من القائمة نعرضها فورا ثم نحدّثها بصمت
    final cached = LocalStore.contacts.isNotEmpty;
    if (cached) {
      _contacts = List.from(LocalStore.contacts);
      _loading = false;
    }
    _load(silent: cached);
    Push.inbox.addListener(_onPush);
    Activity.idle.addListener(_onIdleChanged);
    _startTimers();
  }

  // لا نسأل الخادم والتطبيق في الخلفية او والمستخدم خامل (الاشعارات تغطي ذلك)
  bool get _quiet => _bg || Activity.idle.value;

  // عاد المستخدم بعد خمول: حدّث فورا
  void _onIdleChanged() {
    if (!Activity.idle.value && mounted && !_inChat && !_busy) {
      _load(silent: true);
      _checkInvites();
    }
  }

  // مراقبة الرسائل كل 4 ثوانٍ، وتحديث القائمة كل 20 ثانية، والتحديات كل 6 ثوانٍ،
  // وتتوقف كلها في الخلفية وعند الخمول (الاشعارات تصل من الخادم مباشرة)
  void _startTimers() {
    _timer?.cancel();
    _inviteTimer?.cancel();
    _watchTimer?.cancel();
    _watchTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_quiet) _watchNew();
    });
    _watchNew();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_quiet) return;
      if (!_inChat && !_busy) _load(silent: true);
    });
    _inviteTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      if (_quiet) return;
      _checkInvites();
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      Push.refresh();
      if (_bg) {
        _bg = false;
        if (!_inChat && !_busy) _load(silent: true);
        _checkInvites();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _bg = true;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Push.inbox.removeListener(_onPush);
    Activity.idle.removeListener(_onIdleChanged);
    _timer?.cancel();
    _inviteTimer?.cancel();
    _watchTimer?.cancel();
    _tab.dispose();
    super.dispose();
  }

  void _snack(String t, {int seconds = 3}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(t), duration: Duration(seconds: seconds)),
    );
  }

  // وصل اشعار والتطبيق مفتوح: حدّث القائمة فوراً
  void _onPush() {
    if (mounted && !_inChat && !_busy) _load(silent: true);
  }

  // فحص خفيف (طلب واحد صغير) كل 3 ثوانٍ: هل وصلتني رسالة جديدة؟
  // يعمل الصوت فوراً بدل انتظار تحميل القائمة كاملة (عدة طلبات متتالية).
  Future<void> _watchNew() async {
    if (_watchBusy || !mounted) return;
    _watchBusy = true;
    try {
      final me = LocalStore.personalNumber;
      if (me.isEmpty) return;
      final rows = await ApiClient.getRows('messages', {
        'select': 'id,sender_number',
        'receiver_number': 'eq.$me',
        'order': 'id.desc',
        'limit': '1',
      });
      final id = rows.isEmpty ? 0 : (int.tryParse('${rows.first['id']}') ?? 0);
      if (_lastMsgId >= 0 && id > _lastMsgId && !_inChat) {
        Alerts.ping();
        if (!_busy) _load(silent: true);
      }
      if (id > _lastMsgId) _lastMsgId = id;
    } catch (_) {
    } finally {
      _watchBusy = false;
    }
  }

  Future<void> _checkInvites() async {
    if (_inviteBusy || !mounted) return;
    _inviteBusy = true;
    try {
      final list = await Challenges.pendingForMe();
      for (final c in list) {
        final id = '${c['id']}';
        if (_seenInvites.contains(id) || kSeenInvites.contains(id)) continue;
        _seenInvites.add(id);
        kSeenInvites.add(id);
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
    var failed = false;
    // المجموعات (منفصلة حتى لا تتعطل قائمة الاصدقاء اذا لم يُشغَّل كود SQL)
    // تعمل بالتوازي مع طلبات الاصدقاء بدل ان تنتظرها، وتُرجع عدد غير المقروء
    final Future<int> groupsFut = () async {
      var gTotal = 0;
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
          final seen = await GroupSeen.all();
          int minSeen = seen['${ids.first}'] ?? 0;
          for (final g in ids) {
            final s = seen['$g'] ?? 0;
            if (s < minSeen) minSeen = s;
          }
          // اسماء المجموعات ورسائلها غير المقروءة لا يعتمدان على بعضهما: بالتوازي
          final results = await Future.wait<List>([
            ApiClient.getRows('groups', {
              'select': 'id,name,creator_number',
              'id': 'in.(${ids.join(',')})',
              'order': 'id.asc',
            }),
            ApiClient.getRows('messages', {
              'select': 'id,group_id',
              'group_id': 'in.(${ids.join(',')})',
              'sender_number': 'neq.$me',
              'id': 'gt.$minSeen',
            }),
          ]);
          final gs = results[0];
          final msgs = results[1];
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
              'creator': (g['creator_number'] ?? '').toString(),
              'unread': gcounts[gid] ?? 0,
            });
          }
          gTotal += gcounts.values.fold<int>(0, (a, b) => a + b);
        }
        _groups = groups;
      } catch (_) {}
      _groupsLoaded = true;
      return gTotal;
    }();
    try {
      final unreadFut = ApiClient.getRows('messages', {
        'select': 'sender_number',
        'receiver_number': 'eq.$me',
        'is_read': 'eq.false',
      });
      unreadFut.catchError((_) => <dynamic>[]); // يمنع خطأ غير معالج اذا فشل الاول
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
      final unreadRows = await unreadFut;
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

      // صور الاصدقاء تُطلب بالتوازي مع الملفات الشخصية (لا تعطّل القائمة اذا فشلت)
      final Future<List> prFut = nums.isEmpty
          ? Future<List>.value(<dynamic>[])
          : ApiClient.getRows('profiles', {
              'select': 'personal_number,photo_name',
              'personal_number': 'in.(${nums.join(',')})',
            }).catchError((_) => <dynamic>[]);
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
          final pr = await prFut;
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
      failed = true;
      if (_contacts.isEmpty) _contacts = List.from(LocalStore.contacts);
    }

    // المجموعات تعمل بالتوازي مع الاصدقاء (بدأت في اول الدالة) وننتظر نتيجتها هنا
    total += await groupsFut;

    if (!failed) {
      if (_prevUnread >= 0 && total > _prevUnread && mounted) {
        _notifyNew();
      }
      _prevUnread = total;
    }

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
      final r = await ApiClient.rpc('iq_find_user', {'p_number': result});
      if (r is Map) found = Map.from(r);
    } on FormatException catch (e) {
      _snack(
          e.message.contains('too_many')
              ? 'محاولات بحث كثيرة، انتظر قليلا ثم حاول مرة اخرى'
              : 'تعذر البحث، حاول مرة اخرى',
          seconds: 6);
      return;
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
    _snack('تمت إضافة $name كجهة اتصال');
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
                    children: _contacts
                        .where((f) => '${f['friend_number']}' != kSystemNumber)
                        .map<Widget>((f) {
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
    return Column(
      children: [
        _dateStrip(),
        _assistantCard(),
        Expanded(child: _friendsListBody()),
      ],
    );
  }

  Widget _dateStrip() {
    final now = DateTime.now();
    const days = [
      'الاثنين', 'الثلاثاء', 'الاربعاء', 'الخميس', 'الجمعة', 'السبت', 'الاحد'
    ];
    const months = [
      'كانون الثاني', 'شباط', 'آذار', 'نيسان', 'ايار', 'حزيران',
      'تموز', 'آب', 'ايلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول'
    ];
    const hMonths = [
      'محرم', 'صفر', 'ربيع الاول', 'ربيع الاخر', 'جمادى الأولى', 'جمادى الاخرة',
      'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'
    ];
    final greg = '${days[now.weekday - 1]} ${now.day} ${months[now.month - 1]} ${now.year}م';
    String hijri = '';
    try {
      final h = HijriCalendar.fromDate(now);
      hijri = '  •  ${h.hDay} ${hMonths[h.hMonth - 1]} ${h.hYear}هـ';
    } catch (_) {}
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF14161A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kGold, width: 1),
        boxShadow: const [
          BoxShadow(
              color: Color(0x33000000), blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.event, color: kGold, size: 16),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              '$greg$hijri',
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: kGoldLight,
                fontWeight: FontWeight.w800,
                fontSize: 12.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _friendsListBody() {
    if (_contacts.isEmpty) {
      return _emptyNote('لا توجد جهات اتصال بعد - اضغط + وأضف جهة اتصال برقمها الشخصي');
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 90),
      itemCount: _contacts.length,
      itemBuilder: (c, i) {
        final f = _contacts[i];
        final name = (f['name'] ?? 'جهة اتصال').toString();
        final num =
            (f['friend_number'] ?? f['personal_number'] ?? '').toString();
        final online = f['is_online'] == true;
        final unread = (f['unread'] ?? 0) as int;
        return FadeSlideIn(
          index: i,
          child: GoldCard(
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
                if (num != kSystemNumber)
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
            // النقطة الملونة على الصورة تكفي لبيان الحالة، بدون نص
            subtitle: num == kSystemNumber
                ? const Text('الحساب الرسمي ✔')
                : Text(num, textDirection: TextDirection.ltr),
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
        ),
        );
      },
    );
  }

  // بطاقة المساعد الذكي — أداة وليست جهة اتصال (بدون رقم شخصي)
  Widget _assistantCard() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () async {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const AssistantScreen()),
          );
          if (mounted) setState(() {});
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFFE29A), Color(0xFFE6B143)],
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: const [
              BoxShadow(
                  color: Color(0x33E6B143),
                  blurRadius: 8,
                  offset: Offset(0, 3)),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Text('🧞', style: TextStyle(fontSize: 26)),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'مساعد شلونكم الشخصي',
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: 16,
                        color: kNight,
                      ),
                    ),
                    SizedBox(height: 2),
                    Text(
                      'اسألني أي شي يحيرك — 10 عملات يومياً 🪙',
                      style: TextStyle(fontSize: 12, color: kNight),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_back_ios_new, size: 16, color: kNight),
            ],
          ),
        ),
      ),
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

  Future<void> _pushStatusDialog() async {
    var report = 'جار الفحص...';
    var started = false;
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(builder: (c, setD) {
        Future<void> run(bool retry) async {
          setD(() => report = 'جار الفحص...');
          final r = await Push.diagnose(retry: retry);
          if (c.mounted) setD(() => report = r);
        }

        if (!started) {
          started = true;
          run(false);
        }
        return AlertDialog(
          title: const Text('حالة الإشعارات'),
          content: SingleChildScrollView(
            child: SelectableText(report,
                style: const TextStyle(fontSize: 13, height: 1.6)),
          ),
          actions: [
            TextButton(
              onPressed: () => run(true),
              child: const Text('إعادة التسجيل'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('إغلاق'),
            ),
          ],
        );
      }),
    );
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
          } else if (v == 3) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const BlockedScreen()),
            );
          } else if (v == 4) {
            _deleteAccount();
          } else if (v == 5) {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AdminReportsScreen()),
            );
          } else if (v == 8) {
            _pushStatusDialog();
          } else if (v == 9) {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ContactsDeleteScreen(contacts: _contacts),
              ),
            ).then((_) {
              if (mounted) setState(() {});
              _load(silent: true);
            });
          } else if (v == 6) {
            _recoveryKeyDialog();
          } else if (v == 7) {
            launchUrl(Uri.parse(kPrivacyUrl),
                mode: LaunchMode.externalApplication);
          } else if (v == 10) {
            Ads.showPrivacyOptions();
          } else {
            Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotesScreen()),
            );
          }
        },
        itemBuilder: (c) => [
          const PopupMenuItem<int>(
            value: 1,
            child: Row(
              children: [
                Icon(Icons.person, color: kRoyal, size: 20),
                SizedBox(width: 10),
                Text('تعديل الملف الشخصي'),
              ],
            ),
          ),
          const PopupMenuItem<int>(
            value: 2,
            child: Row(
              children: [
                Icon(Icons.edit_note, color: kRoyal, size: 22),
                SizedBox(width: 10),
                Text('ملاحظات'),
              ],
            ),
          ),
          const PopupMenuItem<int>(
            value: 3,
            child: Row(
              children: [
                Icon(Icons.block, color: kRoyal, size: 20),
                SizedBox(width: 10),
                Text('المحظورون'),
              ],
            ),
          ),
          if (LocalStore.personalNumber == kAdminNumber)
            const PopupMenuItem<int>(
              value: 5,
              child: Row(
                children: [
                  Icon(Icons.shield, color: kTurquoise, size: 22),
                  SizedBox(width: 10),
                  Text('لوحة الإدارة', style: TextStyle(fontWeight: FontWeight.bold)),
                ],
              ),
            ),
          const PopupMenuItem<int>(
            value: 6,
            child: Row(
              children: [
                Icon(Icons.vpn_key, color: kRoyal, size: 20),
                SizedBox(width: 10),
                Text('مفتاح الاسترداد'),
              ],
            ),
          ),
          const PopupMenuItem<int>(
            value: 7,
            child: Row(
              children: [
                Icon(Icons.privacy_tip, color: kRoyal, size: 20),
                SizedBox(width: 10),
                Text('سياسة الخصوصية'),
              ],
            ),
          ),
          if (ConsentInformation.instance.getPrivacyOptionsRequirementStatus() ==
              PrivacyOptionsRequirementStatus.required)
            const PopupMenuItem<int>(
              value: 10,
              child: Row(
                children: [
                  Icon(Icons.ad_units, color: kRoyal, size: 20),
                  SizedBox(width: 10),
                  Text('خيارات خصوصية الاعلانات'),
                ],
              ),
            ),
          const PopupMenuItem<int>(
            value: 8,
            child: Row(
              children: [
                Icon(Icons.notifications_active, color: kRoyal, size: 20),
                SizedBox(width: 10),
                Text('حالة الإشعارات'),
              ],
            ),
          ),
          const PopupMenuItem<int>(
            value: 9,
            child: Row(
              children: [
                Icon(Icons.delete_sweep, color: Colors.red, size: 20),
                SizedBox(width: 10),
                Text('حذف جهات اتصال'),
              ],
            ),
          ),
          const PopupMenuItem<int>(
            value: 4,
            child: Row(
              children: [
                Icon(Icons.delete_forever, color: Colors.red, size: 22),
                SizedBox(width: 10),
                Text('حذف الحساب', style: TextStyle(color: Colors.red)),
              ],
            ),
          ),
        ],
      );

  Widget _groupsList() {
    if (!_groupsLoaded && _groups.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: kRoyal));
    }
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
        return FadeSlideIn(
          index: i,
          child: GoldCard(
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
            onLongPress: () => _deleteGroup(
              gid,
              name,
              (g['creator'] ?? '').toString(),
            ),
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
        ),
        );
      },
    );
  }

  Future<void> _deleteGroup(int gid, String name, String creator) async {
    if (creator != LocalStore.personalNumber) {
      _snack('فقط منشئ المجموعة يستطيع حذفها');
      return;
    }
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف المجموعة'),
        content: Text(
          'سيتم حذف مجموعة "$name" مع كل رسائلها لجميع الاعضاء، ولا يمكن التراجع.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ApiClient.rpc('iq_delete_group', {'p_gid': gid});
      _snack('تم حذف المجموعة');
      _load(silent: true);
    } catch (e) {
      _snack('تعذر حذف المجموعة، حاول مرة اخرى', seconds: 5);
    }
  }

  // انشاء مفتاح استرداد جديد (يتطلب كلمة السر ويُبطل المفتاح السابق)
  Future<void> _recoveryKeyDialog() async {
    final passCtrl = TextEditingController();
    final pass = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('مفتاح الاسترداد'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'سيُنشأ مفتاح جديد ويُبطل اي مفتاح سابق. تستعمله لاسترجاع حسابك '
              'اذا نسيت كلمة السر.\n\nاكتب كلمة السر للتأكيد:',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'كلمة السر'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, passCtrl.text),
            child: const Text('انشاء المفتاح'),
          ),
        ],
      ),
    );
    if (pass == null) return;
    if (pass.isEmpty) {
      _snack('اكتب كلمة السر');
      return;
    }
    try {
      final r = await ApiClient.rpc('iq_make_recovery_key', {'p_pass': pass});
      final key = '$r';
      if (key.isEmpty || key == 'null') throw const FormatException('no_key');
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('احفظ مفتاحك'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [RecoveryKeyBox(keyText: key)],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('تم الحفظ'),
            ),
          ],
        ),
      );
    } on FormatException catch (e) {
      _snack(
        e.message.contains('wrong_password')
            ? 'كلمة السر غير صحيحة'
            : e.message.contains('too_many')
                ? 'محاولات كثيرة، انتظر 10 دقائق'
                : 'تعذر انشاء المفتاح',
        seconds: 4,
      );
    } catch (_) {
      _snack('تعذر الاتصال بالخادم', seconds: 4);
    }
  }

  Future<void> _deleteAccount() async {
    final passCtrl = TextEditingController();
    final pass = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('حذف الحساب نهائيا'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'سيتم حذف حسابك وملفك الشخصي واصدقائك والمجموعات التي انشأتها '
              'ورسائلك المرسلة، ولا يمكن التراجع عن ذلك.\n\n'
              'اكتب كلمة السر للتأكيد:',
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(hintText: 'كلمة السر'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(c, passCtrl.text),
            child: const Text('حذف الحساب',
                style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (pass == null) return;
    if (pass.isEmpty) {
      _snack('اكتب كلمة السر');
      return;
    }
    try {
      // 1) تحقق من كلمة السر قبل حذف اي شيء
      final ok = await ApiClient.rpc('iq_check_password', {'p_pass': pass});
      if (ok != true) {
        _snack('كلمة السر غير صحيحة', seconds: 4);
        return;
      }
      // 2) احذف صور وملفات المستخدم (فشل ملف لا يوقف الحذف)
      try {
        final rows = await ApiClient.rpc('iq_my_files', {});
        final paths = <String>{};
        if (rows is List) {
          for (final r in rows) {
            final v = (r is Map ? r['path'] : r)?.toString() ?? '';
            if (v.isNotEmpty) paths.add(v);
          }
        }
        if (LocalStore.photoName.isNotEmpty) paths.add(LocalStore.photoName);
        for (final f in paths) {
          try {
            await ApiClient.deleteStorageFile(f);
          } catch (_) {}
        }
      } catch (_) {}
      // 3) احذف الحساب
      await ApiClient.rpc('iq_delete_account', {'p_pass': pass});
    } on FormatException catch (e) {
      if (e.message.contains('wrong_password')) {
        _snack('كلمة السر غير صحيحة', seconds: 4);
      } else {
        _snack('تعذر حذف الحساب، حاول مرة اخرى', seconds: 5);
      }
      return;
    } catch (_) {
      _snack('تعذر حذف الحساب، تحقق من الاتصال', seconds: 5);
      return;
    }
    // نجح الحذف: امسح كل البيانات المحلية وارجع لشاشة الدخول
    try {
      final p = await SharedPreferences.getInstance();
      await p.clear();
    } catch (_) {}
    await LocalStore.clearSecure();
    LocalStore.name = '';
    LocalStore.personalNumber = '';
    LocalStore.token = '';
    LocalStore.status = '';
    LocalStore.photoPath = '';
    LocalStore.photoName = '';
    LocalStore.photoSyncedPath = '';
    LocalStore.contacts = [];
    LocalStore.messages = [];
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const Screen1Register()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final onFriends = _tab.index == 0;
    final onGames = _tab.index == 2 || _tab.index == 3;
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: onGames
          ? null
          : AppBar(
              backgroundColor: Colors.white,
              surfaceTintColor: Colors.white,
              elevation: 0,
              scrolledUnderElevation: 0.5,
              centerTitle: false,
              iconTheme: const IconThemeData(color: kNight),
              // مستطيل سمائي في اعلى الشاشة بدل اسم التطبيق
              title: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFF5BC8F5), Color(0xFF29A9E8)],
                  ),
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: const [
                    BoxShadow(
                        color: Color(0x3329A9E8),
                        blurRadius: 6,
                        offset: Offset(0, 2)),
                  ],
                ),
                child: Text(
                  _tab.index == 1 ? 'المجموعات' : 'جهات الاتصال',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: 19,
                  ),
                ),
              ),
              actions: [
                IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
                _settingsMenu(),
              ],
              bottom: PreferredSize(
                preferredSize: const Size.fromHeight(2.5),
                child: Container(
                  height: 2.5,
                  decoration: const BoxDecoration(gradient: kGoldGradient),
                ),
              ),
            ),
      body: Stack(
        children: [
          if (onGames)
            const SizedBox.shrink()
          else
            Positioned.fill(
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Color(0xFFF9F8F3), Color(0xFFEEF1F8)],
                  ),
                ),
              ),
            ),
          _loading
              ? const Center(child: CircularProgressIndicator(color: kRoyal))
              : TabBarView(
                  controller: _tab,
                  children: [_friendsList(), _groupsList(), const GamesTab(), const ServicesTab()],
                ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        height: 64,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 8,
        indicatorColor: kGold.withOpacity(0.28),
        selectedIndex: _tab.index,
        onDestinationSelected: (i) {
          if (i == 4) {
            Navigator.push(
              context,
              MaterialPageRoute(
                  builder: (_) => const Screen3Profile(edit: true)),
            );
            return;
          }
          _tab.animateTo(i);
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble, color: kNight),
            label: 'محادثة',
          ),
          NavigationDestination(
            icon: Icon(Icons.groups_outlined),
            selectedIcon: Icon(Icons.groups, color: kNight),
            label: 'مجموعات',
          ),
          NavigationDestination(
            icon: Icon(Icons.sports_esports_outlined),
            selectedIcon: Icon(Icons.sports_esports, color: kNight),
            label: 'ألعاب',
          ),
          NavigationDestination(
            icon: Icon(Icons.widgets_outlined),
            selectedIcon: Icon(Icons.widgets, color: kNight),
            label: 'خدمات',
          ),
          NavigationDestination(
            icon: Icon(Icons.person_outline),
            selectedIcon: Icon(Icons.person, color: kNight),
            label: 'ملفي',
          ),
        ],
      ),
      floatingActionButton: onGames
          ? null
          : FloatingActionButton.extended(
              onPressed: onFriends ? _addFriend : _createGroup,
              backgroundColor: kGold,
              foregroundColor: kNight,
              icon: Icon(onFriends ? Icons.person_add : Icons.group_add),
              label: Text(
                onFriends ? 'إضافة جهة اتصال' : 'مجموعة جديدة',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
    );
  }
}

// ===================== شاشة المحادثة (فردية او مجموعة) =====================

// ===================== المرفقات (مستندات / صوت / فيديو) =====================
// ===================== شاشة حذف جهات الاتصال =====================
// ===================== المساعد الذكي (أداة — ليست جهة اتصال) =====================
// سجل المحادثة يُحفظ محلياً على الجهاز فقط (وليس في جدول الرسائل).
class AssistantScreen extends StatefulWidget {
  const AssistantScreen({super.key});

  @override
  State<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends State<AssistantScreen> {
  static const int kDailyCoins = 10;
  final TextEditingController _ctrl = TextEditingController();
  final ScrollController _scroll = ScrollController();
  List<Map<String, String>> _msgs = [];
  int _coins = kDailyCoins;
  bool _busy = false;

  String get _histKey => 'ai_chat_${LocalStore.personalNumber}';
  String get _coinsKey => 'ai_coins_${LocalStore.personalNumber}';
  String get _dayKey => 'ai_coins_day_${LocalStore.personalNumber}';
  String get _today => DateTime.now().toIso8601String().substring(0, 10);

  @override
  void initState() {
    super.initState();
    _loadLocal();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _loadLocal() async {
    try {
      final p = await SharedPreferences.getInstance();
      List<Map<String, String>> msgs = [];
      final raw = p.getString(_histKey);
      if (raw != null && raw.isNotEmpty) {
        final d = jsonDecode(raw) as List;
        msgs = d.map((e) => Map<String, String>.from(e as Map)).toList();
        // يختفي سجل المحادثة تلقائياً بعد 24 ساعة
        final cutoff = DateTime.now().subtract(const Duration(hours: 24));
        msgs = msgs.where((m) {
          final t = DateTime.tryParse(m['ts'] ?? '');
          return t != null && t.isAfter(cutoff);
        }).toList();
      }
      var coins = p.getInt(_coinsKey) ?? kDailyCoins;
      if (p.getString(_dayKey) != _today) coins = kDailyCoins;
      // ترحيب أول فتح للمساعد (يختفي مع السجل بعد 24 ساعة)
      if (msgs.isEmpty) {
        final myName = LocalStore.name.isEmpty ? 'صديقي' : LocalStore.name;
        msgs.add({
          'role': 'ai',
          'text':
              'أهلاً $myName، شلونك؟ 🧞 أنا مساعدك الشخصي — اسألني أي شي يحيرك',
          'ts': DateTime.now().toIso8601String(),
        });
      }
      if (!mounted) return;
      setState(() {
        _msgs = msgs;
        _coins = coins;
      });
      await _saveLocal();
      _jumpEnd();
    } catch (_) {}
  }

  Future<void> _saveLocal() async {
    try {
      final p = await SharedPreferences.getInstance();
      final trimmed =
          _msgs.length > 200 ? _msgs.sublist(_msgs.length - 200) : _msgs;
      await p.setString(_histKey, jsonEncode(trimmed));
      await p.setInt(_coinsKey, _coins);
      await p.setString(_dayKey, _today);
    } catch (_) {}
  }

  void _jumpEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  void _snack(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _send() async {
    final q = _ctrl.text.trim();
    if (q.isEmpty || _busy) return;
    if (_coins <= 0) {
      _snack('🪙 انتهت عملات اليوم العشر! عد غداً');
      return;
    }
    _ctrl.clear();
    setState(() {
      _msgs.add({
        'role': 'user',
        'text': q,
        'ts': DateTime.now().toIso8601String(),
      });
      _busy = true;
    });
    _jumpEnd();
    try {
      final r = await ApiClient.askAssistant(q);
      final left = int.tryParse('${r['coins_left']}') ?? (_coins - 1);
      if (!mounted) return;
      setState(() {
        _msgs.add({
          'role': 'ai',
          'text': '${r['reply'] ?? '...'}',
          'ts': DateTime.now().toIso8601String(),
        });
        _coins = left < 0 ? 0 : left;
        _busy = false;
      });
      _jumpEnd();
      await _saveLocal();
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _msgs.add({
          'role': 'ai',
          'ts': DateTime.now().toIso8601String(),
          'text': e.message == 'no_coins'
              ? '😮 انتهت عملات اليوم العشر! عد غداً وسأنتظر أسئلتك 🧞'
              : 'عذراً، صار خلل بسيط عندي. جرب مرة ثانية 🙏',
        });
      });
      _jumpEnd();
      await _saveLocal();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _msgs.add({
          'role': 'ai',
          'ts': DateTime.now().toIso8601String(),
          'text': 'تعذر الاتصال بالمساعد، تأكد من الشبكة وجرب مرة ثانية 🙏',
        });
      });
      _jumpEnd();
      await _saveLocal();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF6F7FB),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 0.5,
        iconTheme: const IconThemeData(color: kNight),
        titleSpacing: 0,
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: const BoxDecoration(
                gradient: kGoldGradient,
                shape: BoxShape.circle,
              ),
              child: const Text('🧞', style: TextStyle(fontSize: 22)),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'مساعد شلونكم الشخصي',
                style: TextStyle(
                  color: kNight,
                  fontWeight: FontWeight.w900,
                  fontSize: 17,
                ),
              ),
            ),
          ],
        ),
        actions: [
          Container(
            margin: const EdgeInsets.only(left: 14),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              gradient: kGoldGradient,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🪙', style: TextStyle(fontSize: 14)),
                const SizedBox(width: 4),
                Text(
                  '$_coins',
                  style: const TextStyle(
                    color: kNight,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF9F8F3), Color(0xFFEEF1F8)],
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: ListView.builder(
                controller: _scroll,
                padding: const EdgeInsets.all(14),
                itemCount: _msgs.length + (_busy ? 1 : 0),
                itemBuilder: (c, i) {
                  if (i == _msgs.length) return _typingBubble();
                  final m = _msgs[i];
                  final mine = m['role'] == 'user';
                  return Align(
                    alignment: mine
                        ? AlignmentDirectional.centerEnd
                        : AlignmentDirectional.centerStart,
                    child: Column(
                      crossAxisAlignment: mine
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          margin: const EdgeInsets.symmetric(vertical: 5),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 10),
                          constraints: BoxConstraints(
                              maxWidth:
                                  MediaQuery.of(context).size.width * 0.78),
                          decoration: BoxDecoration(
                            color: mine ? null : Colors.white,
                            gradient: mine ? kGoldGradient : null,
                            borderRadius: BorderRadius.circular(16),
                            boxShadow: const [
                              BoxShadow(
                                  color: Color(0x11091A55),
                                  blurRadius: 4,
                                  offset: Offset(0, 2)),
                            ],
                          ),
                          child: Text(
                            m['text'] ?? '',
                            style: const TextStyle(
                                color: kNight, fontSize: 15, height: 1.5),
                          ),
                        ),
                        GestureDetector(
                          onTap: () {
                            Clipboard.setData(ClipboardData(
                                text: (m['text'] ?? '').toString()));
                            _snack('تم النسخ ✅');
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                                horizontal: 6, vertical: 1),
                            child: Icon(Icons.copy,
                                size: 14, color: Colors.black38),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
            SafeArea(
              top: false,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _ctrl,
                            minLines: 1,
                            maxLines: 4,
                            textInputAction: TextInputAction.send,
                            onSubmitted: (_) => _send(),
                            decoration: InputDecoration(
                              hintText: 'اسأل المساعد...',
                              hintStyle:
                                  const TextStyle(color: Colors.black38),
                              filled: true,
                              fillColor: const Color(0xFFF6F7FB),
                              contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 16, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(24),
                                borderSide: BorderSide.none,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        _busy
                            ? const SizedBox(
                                width: 44,
                                height: 44,
                                child: Center(
                                  child: SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                        color: kGold, strokeWidth: 2),
                                  ),
                                ),
                              )
                            : CircleAvatar(
                                radius: 22,
                                backgroundColor: kGold,
                                child: IconButton(
                                  padding: EdgeInsets.zero,
                                  icon: Icon(
                                    _coins > 0 ? Icons.send : Icons.block,
                                    color: kNight,
                                    size: 20,
                                  ),
                                  onPressed: _send,
                                ),
                              ),
                      ],
                    ),
                    Text(
                      'Made by: Atheer Sami',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.2,
                        shadows: [
                          Shadow(
                              color: Color(0x66000000),
                              offset: Offset(0, 1),
                              blurRadius: 3),
                        ],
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

  Widget _typingBubble() {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Text(
          '🧞 يفكر...',
          style: TextStyle(color: kNight, fontSize: 14),
        ),
      ),
    );
  }
}

class ContactsDeleteScreen extends StatefulWidget {
  final List contacts;
  const ContactsDeleteScreen({super.key, required this.contacts});

  @override
  State<ContactsDeleteScreen> createState() => _ContactsDeleteScreenState();
}

class _ContactsDeleteScreenState extends State<ContactsDeleteScreen> {
  final Set<String> _selected = {};
  bool _busy = false;

  // جهات الاتصال القابلة للحذف (الحساب الرسمي مستثنى)
  List<Map<String, dynamic>> get _items {
    final list = <Map<String, dynamic>>[];
    for (final e in widget.contacts) {
      final m = Map<String, dynamic>.from(e as Map);
      final num = (m['friend_number'] ?? m['personal_number'] ?? '').toString();
      if (num.isEmpty || num == kSystemNumber) continue;
      list.add(m);
    }
    return list;
  }

  Future<void> _confirmDialog() async {
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: const Color(0xFFFFF6C9),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'تأكيد الحذف',
          style: TextStyle(fontWeight: FontWeight.bold, color: kNight),
        ),
        content: Text(
          'سيتم حذف ${_selected.length} جهة اتصال نهائياً من قائمتك ومن قائمة الطرف الآخر أيضاً.',
          style: const TextStyle(color: kNight, height: 1.5),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text(
              'تأكيد الحذف',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('تراجع', style: TextStyle(color: kNight)),
          ),
        ],
      ),
    );
    if (go == true) await _deleteSelected();
  }

  Future<void> _deleteSelected() async {
    setState(() => _busy = true);
    final me = LocalStore.personalNumber;
    var ok = 0;
    for (final num in _selected) {
      var done = false;
      try {
        await ApiClient.rpc('iq_remove_contact', {'p_friend': num});
        done = true;
      } catch (_) {
        // احتياط: حذف مباشر من جدول جهات الاتصال بالاتجاهين
        try {
          await ApiClient.deleteRows('contacts', {
            'owner_number': 'eq.$me',
            'friend_number': 'eq.$num',
          });
          await ApiClient.deleteRows('contacts', {
            'owner_number': 'eq.$num',
            'friend_number': 'eq.$me',
          });
          done = true;
        } catch (_) {}
      }
      if (done) ok++;
    }
    if (!mounted) return;
    if (ok > 0) {
      final n = ok;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حذف $n جهة اتصال')),
      );
    } else {
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تعذر الحذف، تأكد من الاتصال وجرّب مرة اخرى'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(
        title: const Text(
          'حذف جهات اتصال',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: Stack(
        children: [
          const LuxuryBackdrop(),
          items.isEmpty
              ? const Center(
                  child: Text(
                    'لا توجد جهات اتصال',
                    style: TextStyle(color: Colors.black54, fontSize: 16),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(top: 8, bottom: 110),
                  itemCount: items.length,
                  itemBuilder: (c, i) {
                    final f = items[i];
                    final name = (f['name'] ?? 'جهة اتصال').toString();
                    final num =
                        (f['friend_number'] ?? f['personal_number'] ?? '')
                            .toString();
                    final sel = _selected.contains(num);
                    return GoldCard(
                      margin: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      padding: EdgeInsets.zero,
                      child: CheckboxListTile(
                        value: sel,
                        activeColor: Colors.red,
                        checkColor: Colors.white,
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            _selected.add(num);
                          } else {
                            _selected.remove(num);
                          }
                        }),
                        title: Text(
                          name,
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: kNight,
                          ),
                        ),
                        subtitle: Text(num, textDirection: TextDirection.ltr),
                      ),
                    );
                  },
                ),
        ],
      ),
      bottomNavigationBar: (_selected.isEmpty || _busy)
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.red,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _busy ? null : _confirmDialog,
                    child: const Text(
                      'احذف',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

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
  static _AttachmentBubbleState? _active; // رسالة صوتية واحدة تعمل في كل مرة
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

  // الرسائل الصوتية المسجّلة داخل التطبيق اسمها voice_<ثوانٍ>.m4a
  bool get _isVoice => _name.startsWith('voice_');
  Duration get _voiceDur {
    final m = RegExp(r'^voice_(\d+)').firstMatch(_name);
    return Duration(seconds: int.tryParse(m?.group(1) ?? '') ?? 0);
  }

  @override
  void dispose() {
    if (_active == this) _active = null;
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

  // الفيديو يُشغَّل داخل التطبيق (وليس في المتصفح)
  Future<void> _openVideo() async {
    if (_remote.isEmpty) return;
    setState(() => _loading = true);
    try {
      final url = await ApiClient.resolveFileUrl(_remote);
      if (!mounted) return;
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => VideoViewerScreen(url: url, title: _name),
        ),
      );
    } catch (e) {
      _snack('تعذر فتح الفيديو');
    }
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _toggleAudio() async {
    if (_remote.isEmpty) return;
    try {
      final other = _active;
      if (other != null && other != this) {
        try {
          await other._p?.pause();
        } catch (_) {}
      }
      _active = this;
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
    final fg = widget.isMine ? kNight : kRoyal;
    final sub = Colors.black54;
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
            _isVoice ? 'رسالة صوتية' : _name,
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
                : '${fmtDur(_pos)} / ${_dur == Duration.zero ? (_isVoice ? fmtDur(_voiceDur) : fmtSize(_size)) : fmtDur(_dur)}',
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
                : '${widget.type == 'video' ? 'فيديو' : 'مستند'} - ${fmtSize(_size)} - ${widget.type == 'video' ? 'اضغط للتشغيل' : 'اضغط للفتح'}',
            style: TextStyle(color: sub, fontSize: 11),
          ),
        ],
      );
    }

    return GestureDetector(
      onTap: uploading
          ? null
          : (isAudio
              ? _toggleAudio
              : (widget.type == 'video' ? _openVideo : _openExternal)),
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

// ===================== مشغل الفيديو داخل التطبيق =====================
class VideoViewerScreen extends StatefulWidget {
  final String url;
  final String title;
  const VideoViewerScreen({super.key, required this.url, required this.title});

  @override
  State<VideoViewerScreen> createState() => _VideoViewerScreenState();
}

class _VideoViewerScreenState extends State<VideoViewerScreen> {
  VideoPlayerController? _c;
  bool _failed = false;
  bool _landscape = false;
  bool _controls = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      final c = VideoPlayerController.networkUrl(Uri.parse(widget.url));
      _c = c;
      c.addListener(() {
        if (mounted) setState(() {});
      });
      await c.initialize();
      if (!mounted) return;
      await c.play();
      _scheduleHide();
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    _c?.dispose();
    _c = null;
    setState(() => _failed = false);
    _init();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && (_c?.value.isPlaying ?? false)) {
        setState(() => _controls = false);
      }
    });
  }

  void _toggleControls() {
    setState(() => _controls = !_controls);
    if (_controls) _scheduleHide();
  }

  void _togglePlay() {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    if (c.value.isPlaying) {
      c.pause();
      _hideTimer?.cancel();
    } else {
      if (c.value.position >= c.value.duration) c.seekTo(Duration.zero);
      c.play();
      _scheduleHide();
    }
  }

  void _skip(int seconds) {
    final c = _c;
    if (c == null || !c.value.isInitialized) return;
    var t = c.value.position + Duration(seconds: seconds);
    if (t < Duration.zero) t = Duration.zero;
    if (t > c.value.duration) t = c.value.duration;
    c.seekTo(t);
    _scheduleHide();
  }

  Future<void> _toggleLandscape() async {
    _landscape = !_landscape;
    if (_landscape) {
      await SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      await _restoreScreen();
    }
    if (mounted) setState(() {});
    _scheduleHide();
  }

  Future<void> _restoreScreen() async {
    await SystemChrome.setPreferredOrientations([]);
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }

  Future<void> _openInBrowser() async {
    try {
      await launchUrl(
        Uri.parse(widget.url),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _c?.dispose();
    if (_landscape) _restoreScreen();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    final v = c?.value;
    final failed = _failed || (v?.hasError ?? false);
    final ready = v != null && v.isInitialized && !failed;

    Widget body;
    if (failed) {
      body = Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: Colors.white70, size: 48),
            const SizedBox(height: 12),
            const Text(
              'تعذر تشغيل الفيديو',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              children: [
                ElevatedButton(
                  onPressed: _retry,
                  child: const Text('اعادة المحاولة'),
                ),
                OutlinedButton(
                  onPressed: _openInBrowser,
                  style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
                  child: const Text('فتح في المتصفح'),
                ),
              ],
            ),
          ],
        ),
      );
    } else if (!ready) {
      body = const Center(child: CircularProgressIndicator(color: Colors.white));
    } else {
      final vv = v!;
      final cc = c!;
      final pos = vv.position;
      final dur = vv.duration;
      body = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleControls,
        child: Stack(
          children: [
            Center(
              child: AspectRatio(
                aspectRatio: vv.aspectRatio == 0 ? 16 / 9 : vv.aspectRatio,
                child: VideoPlayer(cc),
              ),
            ),
            if (vv.isBuffering)
              const Center(
                child: CircularProgressIndicator(color: Colors.white),
              ),
            if (_controls)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.fromLTRB(12, 24, 12, 12),
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.transparent, Colors.black87],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: VideoProgressIndicator(
                          cc,
                          allowScrubbing: true,
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          colors: const VideoProgressColors(
                            playedColor: kGold,
                            bufferedColor: Colors.white30,
                            backgroundColor: Colors.white12,
                          ),
                        ),
                      ),
                      Directionality(
                        textDirection: TextDirection.ltr,
                        child: Row(
                          children: [
                            Text(
                              '${fmtDur(pos)} / ${fmtDur(dur)}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            ),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.replay_10),
                              color: Colors.white,
                              onPressed: () => _skip(-10),
                            ),
                            IconButton(
                              iconSize: 40,
                              icon: Icon(
                                vv.isPlaying
                                    ? Icons.pause_circle_filled
                                    : Icons.play_circle_fill,
                              ),
                              color: Colors.white,
                              onPressed: _togglePlay,
                            ),
                            IconButton(
                              icon: const Icon(Icons.forward_10),
                              color: Colors.white,
                              onPressed: () => _skip(10),
                            ),
                            const Spacer(),
                            IconButton(
                              icon: Icon(
                                _landscape
                                    ? Icons.fullscreen_exit
                                    : Icons.fullscreen,
                              ),
                              color: Colors.white,
                              onPressed: _toggleLandscape,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      appBar: _landscape
          ? null
          : AppBar(
              title: Text(widget.title, overflow: TextOverflow.ellipsis),
              backgroundColor: kRoyal,
              foregroundColor: Colors.white,
            ),
      body: SafeArea(top: false, child: body),
    );
  }
}

// ===================== مستعرض الصور داخل التطبيق =====================
class ImageGalleryScreen extends StatefulWidget {
  final List<Map> items;
  final int initial;
  final Widget Function(Map m) builder;
  const ImageGalleryScreen({
    super.key,
    required this.items,
    required this.initial,
    required this.builder,
  });

  @override
  State<ImageGalleryScreen> createState() => _ImageGalleryScreenState();
}

class _ImageGalleryScreenState extends State<ImageGalleryScreen> {
  late final PageController _pc = PageController(initialPage: widget.initial);
  late int _i = widget.initial;
  bool _zoomed = false;

  @override
  void dispose() {
    _pc.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.items.length;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        title: Text(n > 1 ? '${_i + 1} / $n' : 'الصورة'),
        backgroundColor: kRoyal,
        foregroundColor: Colors.white,
      ),
      body: PageView.builder(
        controller: _pc,
        itemCount: n,
        physics: _zoomed
            ? const NeverScrollableScrollPhysics()
            : const PageScrollPhysics(),
        onPageChanged: (i) => setState(() {
          _i = i;
          _zoomed = false;
        }),
        itemBuilder: (_, i) => _ZoomablePage(
          key: ValueKey(i),
          onZoom: (z) {
            if (z != _zoomed && mounted) setState(() => _zoomed = z);
          },
          child: widget.builder(widget.items[i]),
        ),
      ),
    );
  }
}

class _ZoomablePage extends StatefulWidget {
  final Widget child;
  final ValueChanged<bool> onZoom;
  const _ZoomablePage({super.key, required this.child, required this.onZoom});

  @override
  State<_ZoomablePage> createState() => _ZoomablePageState();
}

class _ZoomablePageState extends State<_ZoomablePage> {
  final TransformationController _tc = TransformationController();
  Offset _tapAt = Offset.zero;

  @override
  void initState() {
    super.initState();
    _tc.addListener(() => widget.onZoom(_tc.value.getMaxScaleOnAxis() > 1.02));
  }

  @override
  void dispose() {
    _tc.dispose();
    super.dispose();
  }

  void _doubleTap() {
    if (_tc.value.getMaxScaleOnAxis() > 1.02) {
      _tc.value = Matrix4.identity();
    } else {
      const s = 2.5;
      final m = Matrix4.diagonal3Values(s, s, 1.0);
      m.setTranslationRaw(-_tapAt.dx * (s - 1), -_tapAt.dy * (s - 1), 0.0);
      _tc.value = m;
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTapDown: (d) => _tapAt = d.localPosition,
      onDoubleTap: _doubleTap,
      child: InteractiveViewer(
        transformationController: _tc,
        minScale: 1.0,
        maxScale: 5.0,
        child: SizedBox.expand(child: Center(child: widget.child)),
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
          const LuxuryBackdrop(),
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

Future<void> reportUserFlow(
  BuildContext context, {
  required String number,
  required String name,
  int? messageId,
}) async {
  const reasons = [
    'رسائل مسيئة أو تحرش',
    'احتيال أو انتحال شخصية',
    'محتوى غير لائق',
    'رسائل مزعجة (سبام)',
    'سبب آخر',
  ];
  final messenger = ScaffoldMessenger.of(context);
  final reason = await showDialog<String>(
    context: context,
    builder: (c) => SimpleDialog(
      title: Text('الإبلاغ عن $name'),
      children: [
        for (final r in reasons)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(c, r),
            child: Text(r),
          ),
      ],
    ),
  );
  if (reason == null) return;
  try {
    await ApiClient.rpc('iq_report', {
      'p_reported': number,
      'p_reason': reason,
      'p_message_id': messageId,
    });
    messenger.showSnackBar(
      const SnackBar(content: Text('تم ارسال البلاغ، شكرا لك')),
    );
  } on FormatException catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          e.message.contains('too_many')
              ? 'ارسلت بلاغات كثيرة اليوم، حاول غدا'
              : 'تعذر ارسال البلاغ',
        ),
      ),
    );
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('تعذر ارسال البلاغ، تحقق من الاتصال')),
    );
  }
}

Future<bool> blockUserFlow(
  BuildContext context, {
  required String number,
  required String name,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('حظر $name'),
      content: const Text(
        'لن تصلك رسائله ولن يستطيع اضافتك او تحديك، وسيُحذف من اصدقائك. '
        'يمكنك الغاء الحظر من الاعدادات.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('إلغاء'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(c, true),
          child: const Text('حظر'),
        ),
      ],
    ),
  );
  if (ok != true) return false;
  try {
    await ApiClient.rpc('iq_block', {'p_user': number});
    messenger.showSnackBar(SnackBar(content: Text('تم حظر $name')));
    return true;
  } catch (_) {
    messenger.showSnackBar(
      const SnackBar(content: Text('تعذر الحظر، تحقق من الاتصال')),
    );
    return false;
  }
}

class BlockedScreen extends StatefulWidget {
  const BlockedScreen({super.key});

  @override
  State<BlockedScreen> createState() => _BlockedScreenState();
}

class _BlockedScreenState extends State<BlockedScreen> {
  List _items = [];
  bool _loading = true;
  String _err = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await ApiClient.rpc('iq_my_blocks', {});
      if (!mounted) return;
      setState(() {
        _items = r is List ? r : [];
        _loading = false;
        _err = '';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = 'تعذر تحميل القائمة';
      });
    }
  }

  Future<void> _unblock(String number) async {
    try {
      await ApiClient.rpc('iq_unblock', {'p_user': number});
      await _load();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر الغاء الحظر')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_err.isNotEmpty) {
      body = Center(child: Text(_err));
    } else if (_items.isEmpty) {
      body = const Center(child: Text('لا يوجد مستخدمون محظورون'));
    } else {
      body = ListView.builder(
        itemCount: _items.length,
        itemBuilder: (c, i) {
          final it = _items[i] as Map;
          final number = '${it['personal_number']}';
          final name = '${it['name'] ?? ''}'.trim();
          return ListTile(
            title: Text(name.isEmpty ? number : name),
            subtitle: Text(number, textDirection: TextDirection.ltr),
            trailing: TextButton(
              onPressed: () => _unblock(number),
              child: const Text('الغاء الحظر'),
            ),
          );
        },
      );
    }
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(title: const Text('المحظورون')),
      body: body,
    );
  }
}

// شاشة لوحة الإدارة: تعرض البلاغات المخزّنة في iq_reports وتسمح
// بتجاهل البلاغ أو حظر/رفع حظر عن المُبلَّغ عنه (برقمه الشخصي)، وحذف الرسالة
// المسيئة وتنبيه صاحبها، وإرسال رسائل باسم الإدارة لشخص أو مجموعة أو للكل.
// تظهر فقط لحساب kAdminNumber من قائمة الإعدادات.
class AdminReportsScreen extends StatefulWidget {
  const AdminReportsScreen({super.key});

  @override
  State<AdminReportsScreen> createState() => _AdminReportsScreenState();
}

class _AdminReportsScreenState extends State<AdminReportsScreen> {
  List<Map> _items = [];
  bool _loading = true;
  String _err = '';
  String _busyId = '';
  String _filter = 'new'; // new | banned | ignored | resolved | all
  String _view = 'reports'; // reports | signups
  List<Map> _signups = [];
  bool _signupsLoading = false;
  bool _signupsLoaded = false;
  String _signupsErr = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = '';
    });
    try {
      final r = await ApiClient.rpc('iq_list_reports', {'p_limit': 200});
      if (!mounted) return;
      setState(() {
        _items = r is List ? r.cast<Map>() : [];
        _loading = false;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = e.message == 'not_admin'
            ? 'هذا الحساب ليس حساب إدارة'
            : 'تعذر التحميل: ${e.message}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _err = 'تعذر الاتصال بالخادم';
      });
    }
  }

  List<Map> get _visible => _filter == 'all'
      ? _items
      : _items.where((r) => '${r['status']}' == _filter).toList();

  void _say(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<bool> _confirm(String title, String body, String yes) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes),
          ),
        ],
      ),
    );
    return ok == true;
  }

  // مربع كتابة رسالة. يرجع null عند الالغاء او اذا كان النص فارغا
  Future<String?> _askText(String title, {String initial = ''}) async {
    var text = initial;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: TextFormField(
          initialValue: initial,
          onChanged: (v) => text = v,
          minLines: 3,
          maxLines: 6,
          maxLength: 1000,
          decoration: const InputDecoration(
            hintText: 'اكتب نص الرسالة',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('إرسال'),
          ),
        ],
      ),
    );
    if (ok != true || text.trim().isEmpty) return null;
    return text.trim();
  }

  Future<void> _deleteMessage(Map r) async {
    final ok = await _confirm('حذف الرسالة',
        'ستحذف الرسالة المبلَّغ عنها من المحادثة نهائيا.', 'حذف');
    if (ok) await _act(r, 'delete_message', 'تم حذف الرسالة');
  }

  Future<void> _warn(Map r) async {
    final text = await _askText(
      'تنبيه للمشترك',
      initial:
          'وصلنا بلاغ بخصوص سلوكك في التطبيق. نرجو الالتزام بالقواعد، وتكرار ذلك يعرّض حسابك للحظر.',
    );
    if (text == null) return;
    await _act(r, 'warn', 'تم إرسال التنبيه', text: text);
  }

  Future<void> _sendToAll() async {
    final text = await _askText('رسالة لكل المشتركين');
    if (text == null) return;
    final ok = await _confirm(
        'تأكيد الإرسال للجميع', text, 'إرسال للجميع');
    if (!ok) return;
    try {
      final n = await ApiClient.rpc('iq_admin_broadcast', {'p_text': text});
      _say('تم الإرسال إلى $n مشترك');
    } catch (_) {
      // قد تكون وصلت رغم انقطاع الرد: لا نشجع على الاعادة العمياء
      _say('لم يصل تأكيد الإرسال، تحقق من محادثة الإدارة قبل الإعادة');
    }
  }

  Future<void> _sendToPerson() async {
    var number = '';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('رسالة لمشترك'),
        content: TextField(
          onChanged: (v) => number = v.trim(),
          keyboardType: TextInputType.number,
          maxLength: 9,
          textDirection: TextDirection.ltr,
          decoration: const InputDecoration(
            hintText: 'الرقم الشخصي - 9 ارقام',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('التالي'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (number.length != 9) {
      _say('اكتب رقم شخصي صحيح - 9 ارقام');
      return;
    }
    final text = await _askText('رسالة إلى $number');
    if (text == null) return;
    try {
      await ApiClient.rpc('iq_admin_send', {'p_text': text, 'p_number': number});
      _say('تم الإرسال');
    } on FormatException catch (e) {
      _say(e.message == 'user_not_found'
          ? 'لا يوجد مشترك بهذا الرقم'
          : 'تعذر الإرسال: ${e.message}');
    } catch (_) {
      _say('تعذر الاتصال بالخادم');
    }
  }

  Future<void> _sendToGroup() async {
    List groups;
    try {
      final r = await ApiClient.rpc('iq_admin_list_groups', {});
      groups = r is List ? r : [];
    } catch (_) {
      _say('تعذر تحميل المجموعات');
      return;
    }
    if (!mounted) return;
    if (groups.isEmpty) {
      _say('لا توجد مجموعات');
      return;
    }
    final g = await showDialog<Map>(
      context: context,
      builder: (c) => SimpleDialog(
        title: const Text('اختر المجموعة'),
        children: [
          for (final x in groups)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, x as Map),
              child: Text('${x['name']}  (${x['members']} عضو)'),
            ),
        ],
      ),
    );
    if (g == null || !mounted) return;
    final text = await _askText('رسالة إلى مجموعة ${g['name']}');
    if (text == null) return;
    try {
      await ApiClient.rpc('iq_admin_send', {'p_text': text, 'p_group': g['id']});
      _say('تم الإرسال إلى المجموعة');
    } catch (_) {
      _say('تعذر الإرسال، حاول مرة اخرى');
    }
  }

  Widget _sendBar() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Wrap(
          spacing: 8,
          alignment: WrapAlignment.center,
          children: [
            ElevatedButton.icon(
              onPressed: _sendToAll,
              icon: const Icon(Icons.campaign, size: 18),
              label: const Text('رسالة للكل'),
            ),
            OutlinedButton.icon(
              onPressed: _sendToPerson,
              icon: const Icon(Icons.person, size: 18),
              label: const Text('لمشترك'),
            ),
            OutlinedButton.icon(
              onPressed: _sendToGroup,
              icon: const Icon(Icons.groups, size: 18),
              label: const Text('لمجموعة'),
            ),
          ],
        ),
      );

  Future<void> _act(Map r, String action, String label, {String? text}) async {
    final id = '${r['id']}';
    setState(() => _busyId = id);
    try {
      await ApiClient.rpc('iq_report_action', {
        'p_report_id': r['id'],
        'p_action': action,
        if (text != null) 'p_text': text,
      });
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(label)));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تنفيذ الإجراء، حاول مرة اخرى')),
      );
    } finally {
      if (mounted) setState(() => _busyId = '');
    }
  }

  Widget _statusChip(String s) {
    final map = {
      'new': ['جديد', kRoyal],
      'banned': ['محظور', Colors.red],
      'ignored': ['متجاهل', Colors.grey],
      'resolved': ['تم الحل', Colors.green],
    };
    final v = map[s] ?? [s, Colors.grey];
    return Chip(
      label: Text('${v[0]}', style: const TextStyle(color: Colors.white, fontSize: 11)),
      backgroundColor: v[1] as Color,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Future<void> _loadSignups() async {
    setState(() {
      _signupsLoading = true;
      _signupsErr = '';
    });
    try {
      final r = await ApiClient.rpc('iq_admin_list_signups', {'p_limit': 200});
      if (!mounted) return;
      setState(() {
        _signups = r is List ? r.cast<Map>() : [];
        _signupsLoading = false;
        _signupsLoaded = true;
      });
    } on FormatException catch (e) {
      if (!mounted) return;
      setState(() {
        _signupsLoading = false;
        _signupsErr = e.message == 'not_admin'
            ? 'هذا الحساب ليس حساب إدارة'
            : 'تعذر التحميل: ${e.message}';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _signupsLoading = false;
        _signupsErr = 'تعذر الاتصال بالخادم';
      });
    }
  }

  String _fmtDate(dynamic v) {
    final d = DateTime.tryParse('$v')?.toLocal();
    if (d == null) return '';
    String t(int n) => n.toString().padLeft(2, '0');
    return '${d.year}/${t(d.month)}/${t(d.day)}  ${t(d.hour)}:${t(d.minute)}';
  }

  Widget _viewSwitch() => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            ChoiceChip(
              label: const Text('البلاغات'),
              selected: _view == 'reports',
              onSelected: (_) => setState(() => _view = 'reports'),
            ),
            const SizedBox(width: 8),
            ChoiceChip(
              label: const Text('المسجلون حديثا'),
              selected: _view == 'signups',
              onSelected: (_) {
                setState(() => _view = 'signups');
                _loadSignups();
              },
            ),
          ],
        ),
      );

  Widget _signupsBody() {
    if (_signupsLoading && !_signupsLoaded) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_signupsErr.isNotEmpty) return Center(child: Text(_signupsErr));
    if (_signups.isEmpty) {
      return const Center(child: Text('لا يوجد مشتركون بعد'));
    }
    final total = _signups.first['total_users'];
    return RefreshIndicator(
      onRefresh: _loadSignups,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 24),
        itemCount: _signups.length + 1,
        itemBuilder: (c, i) {
          if (i == 0) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
              child: Text(
                'إجمالي المشتركين: $total',
                style: const TextStyle(
                    fontWeight: FontWeight.bold, color: kNight),
              ),
            );
          }
          final u = _signups[i - 1];
          final name = '${u['name'] ?? ''}'.trim();
          final num = '${u['personal_number'] ?? ''}';
          final online = u['online'] == true;
          final banned = u['is_banned'] == true;
          final devN = int.tryParse('${u['device_accounts'] ?? 0}') ?? 0;
          return GoldCard(
            margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: online ? Colors.green : Colors.red,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        name.isEmpty ? num : name,
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, color: kNight),
                      ),
                    ),
                    if (banned) _statusChip('banned'),
                  ],
                ),
                const SizedBox(height: 4),
                SelectableText(
                  num,
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
                const SizedBox(height: 4),
                Text(
                  'تاريخ التسجيل: ${_fmtDate(u['created_at'])}',
                  style: const TextStyle(fontSize: 11, color: Colors.grey),
                ),
                if (devN >= 2)
                  Text(
                    'حسابات من نفس الهاتف: $devN',
                    style: const TextStyle(fontSize: 11, color: Colors.orange),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _filterBar() {
    final tabs = const [
      ['new', 'جديدة'],
      ['banned', 'محظورون'],
      ['ignored', 'متجاهلة'],
      ['resolved', 'محلولة'],
      ['all', 'الكل'],
    ];
    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        children: [
          for (final t in tabs)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: ChoiceChip(
                label: Text(t[1]),
                selected: _filter == t[0],
                onSelected: (_) => setState(() => _filter = t[0]),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_err.isNotEmpty) {
      body = Center(child: Text(_err));
    } else {
      final list = _visible;
      body = list.isEmpty
          ? const Center(child: Text('لا توجد بلاغات في هذا التصنيف'))
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.builder(
                padding: const EdgeInsets.only(bottom: 24),
                itemCount: list.length,
                itemBuilder: (c, i) {
                  final r = list[i];
                  final id = '${r['id']}';
                  final busy = _busyId == id;
                  final status = '${r['status']}';
                  final reportedName = '${r['reported_name'] ?? ''}'.trim();
                  final reportedNum = '${r['reported']}';
                  final reporterName = '${r['reporter_name'] ?? ''}'.trim();
                  final reporterNum = '${r['reporter']}';
                  final content = '${r['message_content'] ?? ''}';
                  final reason = '${r['reason'] ?? ''}';
                  return GoldCard(
                    margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'عن: ${reportedName.isEmpty ? reportedNum : reportedName}',
                                style: const TextStyle(fontWeight: FontWeight.bold, color: kNight),
                              ),
                            ),
                            _statusChip(status),
                          ],
                        ),
                        Text(reportedNum,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        const SizedBox(height: 6),
                        Text('السبب: $reason',
                            style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (content.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: kBeige,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(content, maxLines: 4, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Text(
                          'من: ${reporterName.isEmpty ? reporterNum : reporterName} ($reporterNum)',
                          style: const TextStyle(fontSize: 11, color: Colors.grey),
                          textDirection: TextDirection.rtl,
                        ),
                        if (r['message_deleted'] == true)
                          const Text('✔ تم حذف الرسالة',
                              style: TextStyle(fontSize: 12, color: Colors.green)),
                        if (r['warned_at'] != null)
                          const Text('✔ تم إرسال التنبيه',
                              style: TextStyle(fontSize: 12, color: Colors.green)),
                        const SizedBox(height: 10),
                        if (busy)
                          const Center(
                              child: Padding(
                            padding: EdgeInsets.all(6),
                            child: SizedBox(
                                width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                          ))
                        else
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (r['message_id'] != null &&
                                  r['message_deleted'] != true)
                                OutlinedButton.icon(
                                  onPressed: () => _deleteMessage(r),
                                  icon: const Icon(Icons.delete, size: 18, color: Colors.red),
                                  label: const Text('حذف الرسالة'),
                                ),
                              OutlinedButton.icon(
                                onPressed: () => _warn(r),
                                icon: const Icon(Icons.warning_amber, size: 18, color: Colors.orange),
                                label: Text(r['warned_at'] == null
                                    ? 'إرسال تنبيه'
                                    : 'تنبيه مرة اخرى'),
                              ),
                              if (status != 'ignored' && status != 'banned')
                                OutlinedButton(
                                  onPressed: () => _act(r, 'ignore', 'تم تجاهل البلاغ'),
                                  child: const Text('تجاهل'),
                                ),
                              if (status != 'banned')
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.red),
                                  onPressed: () => _act(r, 'ban', 'تم حظر المستخدم'),
                                  child: const Text('حظر', style: TextStyle(color: Colors.white)),
                                ),
                              if (status == 'banned')
                                ElevatedButton(
                                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                                  onPressed: () => _act(r, 'unban', 'تم رفع الحظر'),
                                  child: const Text('رفع الحظر', style: TextStyle(color: Colors.white)),
                                ),
                            ],
                          ),
                      ],
                    ),
                  );
                },
              ),
            );
    }
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(title: const Text('لوحة الإدارة')),
      body: Column(
        children: [
          const SizedBox(height: 8),
          _viewSwitch(),
          const SizedBox(height: 4),
          _sendBar(),
          if (_view == 'reports') ...[
            const SizedBox(height: 6),
            _filterBar(),
          ],
          const SizedBox(height: 4),
          Expanded(child: _view == 'signups' ? _signupsBody() : body),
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

class _Screen5ChatState extends State<Screen5Chat>
    with WidgetsBindingObserver {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  List _msgs = [];
  final List _pending = [];
  final Map<Object, int> _pbase = {}; // اكبر رقم رسالة كان معروفا وقت ارسال كل رسالة معلّقة
  bool _forceFull = false;
  String _lastSig = '';
  DateTime? _lastEditPoll;
  final Map<String, String> _names = {};
  bool _showPanel = false;
  bool _busy = false;
  bool _online = false;
  bool _typing = false;
  DateTime _lastTypingPing = DateTime.fromMillisecondsSinceEpoch(0);
  int _prevIncoming = -1;
  List _raw = []; // آخر نتيجة خام من الخادم (لدمج الرسائل الجديدة معها)
  int _tick = 0;
  int _namesTried = 0;
  Timer? _timer;
  bool _bgChat = false; // التطبيق في الخلفية: نوقف الجلب الدوري

  // ---- الرسائل الصوتية ----
  static const int _maxVoiceSecs = 150; // دقيقتان ونصف
  rec.AudioRecorder? _recorder;
  bool _recording = false;
  bool _recBusy = false;
  int _recSecs = 0;
  DateTime _recStart = DateTime.now();
  Timer? _recTimer;

  bool get _isGroup => widget.groupId != null;
  bool get _isSystem => !_isGroup && widget.friendNumber == kSystemNumber;

  String _senderName(String n) =>
      n == kSystemNumber ? kSystemName : (_names[n] ?? n);

  @override
  void initState() {
    super.initState();
    _online = widget.isOnline;
    if (_isGroup) _loadNames();
    if (!_isGroup && !_isSystem) _ctrl.addListener(_onTypingChanged);
    WidgetsBinding.instance.addObserver(this);
    Sfx.prepare(); // تجهيز صوت الارسال قبل اول رسالة
    _load();
    Push.inbox.addListener(_onPush);
    Activity.chatOpen++;
    Activity.touch();
    _timer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!_bgChat) _load();
    });
  }

  // يرسل اشارة "اكتب" للخادم بحد اقصى كل 3 ثوانٍ اثناء الكتابة الفعلية
  void _onTypingChanged() {
    if (_isGroup) return;
    if (_ctrl.text.trim().isEmpty) return;
    final now = DateTime.now();
    if (now.difference(_lastTypingPing).inSeconds < 3) return;
    _lastTypingPing = now;
    ApiClient.rpc('iq_set_typing', {'p_to': widget.friendNumber})
        .catchError((_) => null);
  }

  // في الخلفية نوقف الجلب (الاشعارات تصل من الخادم)، وعند العودة نجلب فورا
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final wasBg = _bgChat;
      _bgChat = false;
      if (wasBg && !_busy) _load();
      if (_timer == null || !_timer!.isActive) {
        _load();
        _timer = Timer.periodic(const Duration(seconds: 2), (_) {
          if (!_bgChat) _load();
        });
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _bgChat = true;
      if (_recording) _cancelRecording();
    }
  }

  // وصل اشعار والتطبيق مفتوح: اجلب الجديد فوراً
  void _onPush() {
    if (mounted && !_busy) _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Push.inbox.removeListener(_onPush);
    Activity.chatOpen = max(0, Activity.chatOpen - 1);
    _recTimer?.cancel();
    _recorder?.dispose();
    _timer?.cancel();
    _ctrl.removeListener(_onTypingChanged);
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

  bool _peerBusy = false;
  Future<void> _refreshPeer() async {
    if (_peerBusy) return;
    _peerBusy = true;
    try {
      final r = await ApiClient.rpc('iq_peer_state', {'p_peer': widget.friendNumber});
      if (r is Map && mounted) {
        final on = presenceOnline(r);
        final ty = r['typing'] == true;
        if (on != _online || ty != _typing) {
          setState(() {
            _online = on;
            _typing = ty;
          });
        }
      }
    } catch (_) {}
    _peerBusy = false;
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    final me = LocalStore.personalNumber;
    final peer = widget.friendNumber;
    try {
      _tick++;
      // رسالة ارسلتها ولم تُقرأ بعد: نحدّث حالتها اسرع (كل دورتين) ليتحول رمز العين
      final pendingRead = !_isGroup &&
          _raw.any((m) => m['sender_number'] == me && m['is_read'] != true);
      final full = _forceFull ||
          _raw.isEmpty ||
          _tick % 5 == 0 ||
          (pendingRead && _tick % 2 == 0);
      _forceFull = false;
      final convFilter = <String, String>{
        if (_isGroup)
          'group_id': 'eq.${widget.groupId}'
        else
          'or':
              '(and(sender_number.eq.$me,receiver_number.eq.$peer),and(sender_number.eq.$peer,receiver_number.eq.$me))',
      };
      final List res;
      var edited = false;
      if (!full) {
        // حالة الصديق (يكتب / متصل) دون انتظار: لا تؤخر وصول الرسائل
        if (!_isGroup) _refreshPeer();
        // دورة خفيفة: طلب صغير واحد فيه الرسائل الاحدث من آخر رسالة معروفة فقط
        var last = 0;
        for (final m in _raw) {
          final id = int.tryParse('${m['id']}') ?? 0;
          if (id > last) last = id;
        }
        // نجلب الرسائل الجديدة (id اكبر) + الرسائل المعدّلة حديثاً (edited_at)
        // في طلب واحد حتى يصل التعديل للطرف الآخر مع الدورة الخفيفة نفسها
        final since =
            (_lastEditPoll ?? DateTime.fromMillisecondsSinceEpoch(0)).toIso8601String();
        final editOr = '(id.gt.$last,edited_at.gt.$since)';
        final nu = await ApiClient.getRows('messages', {
          'select': '*',
          'order': 'id.asc',
          if (_isGroup) ...convFilter,
          if (_isGroup) 'or': editOr,
          if (!_isGroup)
            'and': '(${convFilter['or']!},$editOr)',
        });
        _lastEditPoll = DateTime.now().toUtc();
        if (nu.isEmpty) {
          _busy = false;
          return;
        }
        // رسالة ارسلتها الان قد تكون اضيفت للقائمة من رد الارسال (_mergeSent)
        // قبل وصول هذا الرد: لا نضيفها مرة ثانية (كانت تظهر مرتين ثانيتين)
        final seen = <String>{for (final m in _raw) '${m['id']}'};
        final fresh = <Map>[];
        for (final row in nu) {
          final key = '${row['id']}';
          if (row['id'] != null && seen.contains(key)) {
            // رسالة معروفة وصلت معدّلة: نحدّث حقولها في مكانها
            // (نفس المرجع داخل _raw و_msgs فيتحدث العرض معاً)
            for (final old in _raw) {
              if ('${old['id']}' == key) {
                if ('${old['content']}' != '${row['content']}' ||
                    old['edited_at'] != row['edited_at']) {
                  old['content'] = row['content'];
                  old['edited_at'] = row['edited_at'];
                  edited = true;
                }
                break;
              }
            }
            continue;
          }
          seen.add(key);
          fresh.add(row);
        }
        final all = [..._raw, ...fresh];
        res = all.length > 150 ? all.sublist(all.length - 150) : all;
      } else {
        res = (await ApiClient.getRows('messages', {
          'select': '*',
          ...convFilter,
          'order': 'created_at.desc',
          'limit': '150',
        }))
            .reversed
            .toList();
        _lastEditPoll = DateTime.now().toUtc();
        if (!_isGroup) {
          // حالة الصديق: متصل/غير متصل + هل يكتب الان، بطلب واحد
          try {
            final r = await ApiClient.rpc('iq_peer_state', {'p_peer': peer});
            if (r is Map) {
              _online = presenceOnline(r);
              _typing = r['typing'] == true;
            }
          } catch (_) {}
        }
      }
      _raw = res;

      // الرسائل التي حذفتها انت (عندك فقط) لا تظهر لك
      final vis = res
          .where((m) =>
              !(m['sender_number'] == me && m['hidden_for_sender'] == true) &&
              !isGameInviteMsg(m))
          .toList();

      // اكبر رقم لرسالة واردة (العدّ لا ينفع مع نافذة محدودة من الرسائل)
      var incoming = 0;
      for (final m in vis) {
        if (m['sender_number'] != me) {
          final mid = int.tryParse('${m['id']}') ?? 0;
          if (mid > incoming) incoming = mid;
        }
      }
      final hasNew = _prevIncoming >= 0 && incoming > _prevIncoming;
      final changed = vis.length != _msgs.length ||
          (vis.isNotEmpty &&
              _msgs.isNotEmpty &&
              '${vis.last['id']}' != '${_msgs.last['id']}');
      // بصمة بسيطة: اذا لم يتغير شيء ظاهر لا نعيد بناء القائمة (يخفف الثقل)
      var readCount = 0;
      for (final m in vis) {
        if (m['is_read'] == true) readCount++;
      }
      final sig = '${vis.length}:${vis.isEmpty ? 0 : vis.last['id']}:$readCount:$_online:$_typing';
      final same = sig == _lastSig;
      _lastSig = sig;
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
            vis.any((m) =>
                '${m['sender_number']}' != kSystemNumber &&
                !_names.containsKey('${m['sender_number']}'))) {
          _loadNames();
        }
      } else {
        final hasUnread = res.any(
          (m) => m['sender_number'] == peer && m['is_read'] != true,
        );
        if (hasUnread) {
          _markRead();
          // نعتبرها مقروءة محلياً حتى لا نكرر الطلب في كل دورة خفيفة
          for (final m in res) {
            if (m['sender_number'] == peer) m['is_read'] = true;
          }
        }
      }

      if (hasNew) Alerts.ping();
      if (mounted) {
        if (!same || changed || edited) setState(() {});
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
        // معرّف فريد لكل رسالة: إذا أعاد التطبيق الارسال بعد تأخر الشبكة
        // يرفضه الخادم (409) فلا تتكرر الرسالة
        'client_id':
            '${LocalStore.personalNumber}-${DateTime.now().microsecondsSinceEpoch}-${Random().nextInt(1 << 30)}',
      };

  int _maxKnownId() {
    var mx = 0;
    for (final m in _raw) {
      final id = int.tryParse('${m['id']}') ?? 0;
      if (id > mx) mx = id;
    }
    return mx;
  }

  // الرسائل المعلّقة التي وصلت نسختها من الخادم لا تُعرض مرتين
  List _visiblePending() {
    if (_pending.isEmpty) return const [];
    final me = LocalStore.personalNumber;
    final used = <int>{};
    final out = [];
    for (final p in _pending) {
      final base = _pbase[p] ?? 0;
      var matched = false;
      if (p['local_path'] == null) {
        for (final m in _msgs) {
          final id = int.tryParse('${m['id']}') ?? 0;
          if (id <= base || used.contains(id)) continue;
          if (m['sender_number'] == me &&
              m['content'] == p['content'] &&
              m['message_type'] == p['message_type']) {
            used.add(id);
            matched = true;
            break;
          }
        }
      }
      if (!matched) out.add(p);
    }
    return out;
  }

  // يضيف الصف الراجع من الخادم فورا بدون انتظار دورة الجلب التالية
  void _mergeSent(List rows) {
    if (rows.isEmpty || rows.first is! Map) return;
    final row = Map<String, dynamic>.from(rows.first as Map);
    if (isGameInviteMsg(row)) return;
    final id = '${row['id']}';
    if (!_raw.any((m) => '${m['id']}' == id)) _raw = [..._raw, row];
    if (!_msgs.any((m) => '${m['id']}' == id)) _msgs = [..._msgs, row];
    _forceFull = true; // دورة كاملة قادمة تتأكد من عدم ضياع رسالة وصلت قبلها
  }

  Future<void> _send(String type, String content) async {
    final msg = _base(type, content);
    _pbase[msg] = _maxKnownId();
    setState(() {
      _showPanel = false;
      _pending.add(msg);
    });
    _scrollToEnd();
    // الصوت بعد رسم الرسالة مباشرة: تشغيله اثناء بناء الشاشة كان يقطع بدايته
    WidgetsBinding.instance.addPostFrameCallback((_) => Sfx.play(SfxKind.send));
    try {
      _mergeSent(await ApiClient.insertReturning('messages', msg));
    } catch (e) {
      _snack('تعذر ارسال الرسالة\n$e', seconds: 6);
    }
    _pending.remove(msg);
    _pbase.remove(msg);
    if (mounted) {
      setState(() {});
      _scrollToEnd();
    }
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
      _mergeSent(await ApiClient.insertReturning('messages', toSend));
    } catch (e) {
      _snack('تعذر ارسال الصورة\n$e', seconds: 8);
    }
    _pending.remove(msg);
    if (mounted) {
      setState(() {});
      _scrollToEnd();
    }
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
            _attachTile(c, Icons.location_on, 'الموقع', 'location'),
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
          if (kind == 'location') {
            _sendLocation();
          } else {
            _sendPicked(kind);
          }
        },
      );

  // بدء التسجيل: اضغط الميكروفون ثم ✓ للارسال او ✕ للالغاء
  Future<void> _sendLocation() async {
    try {
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied) {
        p = await Geolocator.requestPermission();
      }
      if (p == LocationPermission.denied ||
          p == LocationPermission.deniedForever) {
        _snack('لم يتم منح صلاحية الموقع');
        return;
      }
      _snack('جارٍ تحديد الموقع...');
      final pos = await Geolocator.getCurrentPosition();
      await _send(
        'location',
        '${pos.latitude.toStringAsFixed(6)},${pos.longitude.toStringAsFixed(6)}',
      );
    } catch (e) {
      _snack('تعذر تحديد الموقع\n$e', seconds: 5);
    }
  }

  Widget _locationCard(double? lat, double? lng) {
    final ok = lat != null && lng != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.location_on, size: 16, color: Color(0xFFC9890F)),
            SizedBox(width: 4),
            Text(
              'الموقع',
              style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black87),
            ),
          ],
        ),
        if (ok) ...[
          const SizedBox(height: 4),
          Text(
            '${lat!.toStringAsFixed(5)}, ${lng!.toStringAsFixed(5)}',
            style: const TextStyle(fontSize: 12, color: Colors.black54),
          ),
        ],
        const SizedBox(height: 6),
        TextButton.icon(
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            minimumSize: Size.zero,
            backgroundColor: const Color(0xFFF6EEDC),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
          onPressed: ok
              ? () async {
                  final uri = Uri.parse('geo:$lat,$lng?q=$lat,$lng');
                  try {
                    await launchUrl(uri, mode: LaunchMode.externalApplication);
                  } catch (_) {
                    _snack('لا يوجد تطبيق خرائط');
                  }
                }
              : null,
          icon: const Icon(Icons.map_outlined, size: 16, color: Color(0xFFC9890F)),
          label: const Text(
            'افتح في الخرائط',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: Color(0xFFC9890F),
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _startRecording() async {
    if (_recording || _recBusy) return;
    _recBusy = true;
    try {
      final r = _recorder ??= rec.AudioRecorder();
      if (!await r.hasPermission()) {
        _snack('يلزم السماح باستخدام الميكروفون من اعدادات الهاتف لتسجيل رسالة صوتية',
            seconds: 5);
        return;
      }
      final path =
          '${Directory.systemTemp.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';
      await r.start(
        const rec.RecordConfig(
          encoder: rec.AudioEncoder.aacLc,
          bitRate: 48000,
          sampleRate: 32000,
          numChannels: 1,
        ),
        path: path,
      );
      _recStart = DateTime.now();
      _recSecs = 0;
      _recTimer?.cancel();
      _recTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (!mounted) return;
        _recSecs++;
        if (_recSecs >= _maxVoiceSecs) {
          _snack('وصلت الحد الاقصى للرسالة الصوتية');
          _stopAndSendRecording();
        } else {
          setState(() {});
        }
      });
      if (mounted) setState(() => _recording = true);
    } catch (e) {
      _snack('تعذر بدء التسجيل', seconds: 4);
    } finally {
      _recBusy = false;
    }
  }

  Future<void> _cancelRecording() async {
    _recTimer?.cancel();
    final r = _recorder;
    if (mounted) setState(() => _recording = false);
    try {
      await r?.cancel();
    } catch (_) {}
  }

  Future<void> _stopAndSendRecording() async {
    if (!_recording || _recBusy) return;
    _recBusy = true;
    _recTimer?.cancel();
    final secs =
        (DateTime.now().difference(_recStart).inMilliseconds / 1000).round();
    String? path;
    try {
      path = await _recorder?.stop();
    } catch (_) {
      path = null;
    }
    _recBusy = false;
    if (mounted) setState(() => _recording = false);
    if (path == null || path.isEmpty) {
      _snack('تعذر حفظ التسجيل');
      return;
    }
    final file = File(path);
    if (secs < 1) {
      try {
        await file.delete();
      } catch (_) {}
      _snack('التسجيل قصير جدا');
      return;
    }
    int size = 0;
    try {
      size = await file.length();
    } catch (_) {}
    await _sendVoice(file, secs, size);
  }

  Future<void> _sendVoice(File file, int secs, int size) async {
    final name = 'voice_$secs.m4a';
    final content = '$name||$size';
    final msg = {
      ..._base('audio', content),
      'local_path': file.path,
    };
    setState(() {
      _showPanel = false;
      _pending.add(msg);
    });
    _scrollToEnd();
    try {
      final stored = await ApiClient.uploadFile(file, name);
      final toSend = _base('audio', content);
      toSend['image_path'] = stored;
      _mergeSent(await ApiClient.insertReturning('messages', toSend));
      WidgetsBinding.instance
          .addPostFrameCallback((_) => Sfx.play(SfxKind.send));
    } catch (e) {
      _snack('تعذر ارسال الرسالة الصوتية\n$e', seconds: 8);
    }
    _pending.remove(msg);
    try {
      await file.delete();
    } catch (_) {}
    if (mounted) {
      setState(() {});
      _scrollToEnd();
    }
  }

  // شريط التسجيل: ✕ إلغاء، المؤقت، ✓ إرسال
  Widget _recordingRow() {
    return Row(
      children: [
        IconButton(
          tooltip: 'إلغاء',
          icon: const Icon(Icons.close, color: Colors.red, size: 28),
          onPressed: _cancelRecording,
        ),
        const SizedBox(width: 6),
        Container(
          width: 12,
          height: 12,
          decoration:
              const BoxDecoration(color: Colors.red, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(
          fmtDur(Duration(seconds: _recSecs)),
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Text(
            'جاري التسجيل... اضغط ✓ للارسال',
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: Colors.black54, fontSize: 13),
          ),
        ),
        GestureDetector(
          onTap: _stopAndSendRecording,
          child: Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(
              gradient: kHeaderGradient,
              shape: BoxShape.circle,
              border: Border.fromBorderSide(
                BorderSide(color: kGoldLight, width: 1.8),
              ),
            ),
            child: const Icon(Icons.check, color: Colors.white, size: 24),
          ),
        ),
      ],
    );
  }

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
      _mergeSent(await ApiClient.insertReturning('messages', toSend));
    } catch (e) {
      _snack('تعذر ارسال الملف\n$e', seconds: 8);
    }
    _pending.remove(msg);
    if (mounted) {
      setState(() {});
      _scrollToEnd();
    }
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

  void _otherMsgMenu(Map m) {
    final isText = (m['message_type'] ?? 'text') == 'text';
    final sender = (m['sender_number'] ?? '').toString();
    final name = _isGroup ? _senderName(sender) : widget.friendName;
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
            if (sender != kSystemNumber) ...[
            ListTile(
              leading: const Icon(Icons.flag, color: Colors.orange),
              title: const Text('إبلاغ عن الرسالة'),
              onTap: () {
                Navigator.pop(c);
                reportUserFlow(
                  context,
                  number: sender,
                  name: name,
                  messageId: int.tryParse('${m['id']}'),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.block, color: Colors.red),
              title: Text('حظر $name'),
              onTap: () async {
                Navigator.pop(c);
                final done =
                    await blockUserFlow(context, number: sender, name: name);
                if (done && mounted) {
                  if (_isGroup) {
                    _load();
                  } else {
                    Navigator.pop(context);
                  }
                }
              },
            ),
            ],
          ],
        ),
      ),
    );
  }

  // التعديل متاح للرسائل النصية الخاصة بي فقط، خلال 10 ثوانٍ من الارسال
  // (وبشرط انها غير معدّلة سابقاً). النافذة تعتمد على وقت الخادم مع تصحيح الساعة.
  bool _canEdit(Map m) {
    if ((m['message_type'] ?? 'text').toString() != 'text') return false;
    if (m['edited_at'] != null) return false;
    final raw = m['created_at'];
    if (raw == null) return false;
    final d = DateTime.tryParse(raw.toString());
    if (d == null) return false;
    final age = DateTime.now()
        .toUtc()
        .add(ApiClient.clockOffset)
        .difference(d.toUtc());
    return age >= const Duration(seconds: -3) &&
        age <= const Duration(seconds: 10);
  }

  Future<void> _editMessage(Map m) async {
    final ctrl = TextEditingController(text: (m['content'] ?? '').toString());
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('تعديل الرسالة'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          maxLines: 3,
          decoration: const InputDecoration(hintText: 'اكتب النص الجديد'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('الغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حفظ'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final t = ctrl.text.trim();
    if (t.isEmpty || t == (m['content'] ?? '').toString()) return;
    try {
      final ts = DateTime.now().toUtc().toIso8601String();
      await ApiClient.updateRows('messages', {
        'id': 'eq.${m['id']}',
      }, {
        'content': t,
        'edited_at': ts,
      });
      if (!mounted) return;
      setState(() {
        m['content'] = t;
        m['edited_at'] = ts;
      });
    } catch (_) {
      _snack('تعذر التعديل — ربما انتهت مدة الـ 10 ثوانٍ', seconds: 4);
    }
  }

  void _msgMenu(Map m) {
    final canEdit = _canEdit(m);
    showModalBottomSheet(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canEdit)
              ListTile(
                leading: const Icon(Icons.edit, color: kRoyal),
                title: const Text('تعديل'),
                onTap: () {
                  Navigator.pop(c);
                  _editMessage(m);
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

  // مستعرض الصور: كل صور المحادثة بالترتيب، مع تمرير يمينا ويسارا وتكبير
  void _openImage(Map m) {
    final all = <Map>[];
    for (final e in [..._msgs, ..._visiblePending()]) {
      if (e is! Map) continue;
      if ((e['message_type'] ?? '').toString() != 'image') continue;
      final has = (e['image_path'] ?? '').toString().isNotEmpty ||
          (e['local_path'] ?? '').toString().isNotEmpty;
      if (has) all.add(e);
    }
    var idx = all.indexWhere(
      (e) => identical(e, m) || (e['id'] != null && e['id'] == m['id']),
    );
    if (idx < 0) {
      all.add(m);
      idx = all.length - 1;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ImageGalleryScreen(
          items: all,
          initial: idx,
          builder: (mm) => _imageOf(mm, fit: BoxFit.contain),
        ),
      ),
    );
  }

  // عين مغمضة = وصلت الرسالة، عين مفتوحة = قرأها الصديق
  Widget _readIcon(Map m) {
    if (_isGroup) return const SizedBox();
    final isMine = m['sender_number'] == LocalStore.personalNumber;
    if (!isMine) return const SizedBox();
    final read = m['is_read'] == true;
    return Icon(
      read ? Icons.visibility : Icons.visibility_off,
      size: 15,
      color: read ? kRoyal : Colors.black38,
    );
  }

  String _timeOf(Map m) {
    final raw = m['created_at'];
    if (raw == null) return '';
    final d = DateTime.tryParse(raw.toString());
    if (d == null) return '';
    final t = d.toLocal();
    final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final mm = t.minute.toString().padLeft(2, '0');
    return '$h12:$mm ${t.hour < 12 ? 'ص' : 'م'}';
  }

  // الوقت وعلامات الاستلام تحت الفقاعة وليس بداخلها
  Widget _metaRow(Map m) {
    final time = _timeOf(m);
    final icon = _readIcon(m);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (time.isNotEmpty)
            Text(
              time,
              style: const TextStyle(fontSize: 10, color: Colors.black45),
            ),
          if (m['edited_at'] != null) ...[
            const SizedBox(width: 5),
            const Text(
              'معدّلة',
              style: TextStyle(
                fontSize: 10,
                color: kRoyal,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
          if (time.isNotEmpty && icon is! SizedBox) const SizedBox(width: 4),
          icon,
          if ((m['message_type'] ?? 'text') == 'text')
            GestureDetector(
              onTap: () {
                Clipboard.setData(
                  ClipboardData(text: (m['content'] ?? '').toString()),
                );
                _snack('تم النسخ ✅');
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6),
                child:
                    Icon(Icons.copy, size: 13, color: Colors.black38),
              ),
            ),
        ],
      ),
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
    if (type == 'location') {
      final parts = (m['content'] ?? '').toString().split(',');
      final lat = parts.isNotEmpty ? double.tryParse(parts[0]) : null;
      final lng = parts.length > 1 ? double.tryParse(parts[1]) : null;
      return _locationCard(lat, lng);
    }
    if (type == 'file' || type == 'audio' || type == 'video') {
      return AttachmentBubble(m: m, type: type, isMine: isMine);
    }
    final content = (m['content'] ?? '').toString();
    if (type == 'sticker') {
      final s = findSticker(content);
      if (s != null) {
        return SizedBox(width: 150, height: 130, child: stickerCard(s));
      }
    }
    final body = Text(
      content,
      style: GoogleFonts.notoSansArabic(
        color: Colors.black87,
        fontSize: 16,
        height: 1.5,
      ),
    );
    if (!(!isMine && !_isGroup && content.startsWith('🎮'))) return body;
    return GestureDetector(
      onTap: _openGameInvite,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          body,
          const SizedBox(height: 4),
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.sports_esports, size: 14, color: Color(0xFFC9890F)),
              SizedBox(width: 4),
              Text(
                'اضغط لفتح الدعوة',
                style: TextStyle(
                  fontSize: 12,
                  color: Color(0xFFC9890F),
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _openGameInvite() async {
    try {
      final rows = await ApiClient.getRows('game_challenges', {
        'select': '*',
        'challenger_number': 'eq.${widget.friendNumber}',
        'challenged_number': 'eq.${LocalStore.personalNumber}',
        'status': 'eq.pending',
        'order': 'created_at.desc',
        'limit': '1',
      });
      if (rows.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('انتهى هذا التحدي')),
        );
        return;
      }
      final c = Map.from(rows.first as Map);
      kSeenInvites.add('${c['id']}');
      if (!mounted) return;
      await openInviteFlow(
        context,
        c: c,
        oppNumber: widget.friendNumber,
        oppName: widget.friendName,
      );
    } catch (_) {}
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
    if (_isSystem) {
      return iqAppBar(
        center: false,
        title: const Row(children: [
          Icon(Icons.verified, color: kGoldLight),
          SizedBox(width: 8),
          Expanded(
            child: Text(
              kSystemName,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
          ),
        ]),
      );
    }
    return iqAppBar(
      center: false,
      actions: [
        PopupMenuButton<int>(
          icon: const Icon(Icons.more_vert),
          onSelected: (v) async {
            if (v == 1) {
              reportUserFlow(
                context,
                number: widget.friendNumber,
                name: widget.friendName,
              );
            } else {
              final done = await blockUserFlow(
                context,
                number: widget.friendNumber,
                name: widget.friendName,
              );
              if (done && mounted) Navigator.pop(context);
            }
          },
          itemBuilder: (c) => const [
            PopupMenuItem<int>(value: 1, child: Text('إبلاغ عن المستخدم')),
            PopupMenuItem<int>(value: 2, child: Text('حظر المستخدم')),
          ],
        ),
      ],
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
          Row(
            children: [
              Flexible(
                child: Text(
                  widget.friendName,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      fontSize: 19, fontWeight: FontWeight.bold),
                ),
              ),
              if (_typing) ...[
                const SizedBox(width: 8),
                const TypingPen(),
              ],
            ],
          ),
          Row(
            children: [
              Text(
                widget.friendNumber,
                style: const TextStyle(fontSize: 12, color: Colors.white70),
                textDirection: TextDirection.ltr,
              ),
              const SizedBox(width: 6),
              // النقطة الملونة فقط تبيّن الحالة (بدون نص متصل/غير متصل)
              Container(
                width: 9,
                height: 9,
                decoration: BoxDecoration(
                  color: _online ? Colors.greenAccent : Colors.redAccent,
                  shape: BoxShape.circle,
                ),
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
    final shown = [..._msgs, ..._visiblePending()];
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
          Positioned.fill(
            child: Container(color: const Color(0xFFEFF1F6)),
          ),
          Column(
            children: [
              if (!_isGroup && !_isSystem)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF6E0),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: kGold.withOpacity(0.5)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.lock_outline, size: 16, color: kGoldDeep),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'المحادثات محمية ولايمكن الاطلاع عليها من اي مستخدم',
                          style: TextStyle(fontSize: 12, color: Colors.black54),
                        ),
                      ),
                    ],
                  ),
                ),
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
                              onLongPress: m['id'] != null
                                  ? () => (isMine
                                      ? _msgMenu(m)
                                      : _otherMsgMenu(m))
                                  : null,
                              child: Column(
                            crossAxisAlignment: isMine
                                ? CrossAxisAlignment.end
                                : CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Builder(builder: (_) {
                                // الملصقات بلا خلفية ولا فقاعة محادثة حولها
                                final isSticker =
                                    (m['message_type'] ?? 'text')
                                            .toString() ==
                                        'sticker';
                                final nameTag = (_isGroup && !isMine)
                                    ? Padding(
                                        padding: const EdgeInsets.only(
                                            bottom: 4, right: 12, left: 12),
                                        child: Text(
                                          _senderName(sender),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.bold,
                                            color: kRoyal,
                                          ),
                                        ),
                                      )
                                    : const SizedBox.shrink();
                                if (isSticker) {
                                  return Column(
                                    crossAxisAlignment: isMine
                                        ? CrossAxisAlignment.end
                                        : CrossAxisAlignment.start,
                                    children: [
                                      nameTag,
                                      Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                            12, 4, 12, 0),
                                        child: _bubbleBody(m, isMine),
                                      ),
                                    ],
                                  );
                                }
                                return Container(
                                  constraints: BoxConstraints(maxWidth: maxW),
                                  margin:
                                      const EdgeInsets.fromLTRB(12, 4, 12, 0),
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
                                    boxShadow: const [
                                      BoxShadow(
                                        color: Color(0x14000000),
                                        blurRadius: 4,
                                        offset: Offset(0, 1),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      if (_isGroup && !isMine)
                                        Padding(
                                          padding: const EdgeInsets.only(
                                              bottom: 4),
                                          child: Text(
                                            _senderName(sender),
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: kRoyal,
                                            ),
                                          ),
                                        ),
                                      _bubbleBody(m, isMine),
                                    ],
                                  ),
                                );
                              }),
                              _metaRow(m),
                            ],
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
              if (_isSystem)
                const SafeArea(
                  top: false,
                  child: Padding(
                    padding: EdgeInsets.all(14),
                    child: Text(
                      'رسائل رسمية من الإدارة، ولا يمكن الرد عليها',
                      style: TextStyle(color: Colors.black54),
                    ),
                  ),
                )
              else
              Container(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                      top: BorderSide(color: Color(0xFFE8E8EE), width: 1)),
                ),
                child: SafeArea(
                  top: false,
                  child: _recording ? _recordingRow() : Row(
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
                          style: GoogleFonts.notoSansArabic(
                            fontSize: 16,
                            height: 1.4,
                            color: Colors.black87,
                          ),
                          decoration: InputDecoration(
                            hintText: 'اكتب رسالتك...',
                            hintStyle: GoogleFonts.notoSansArabic(
                              fontSize: 15,
                              color: Colors.black45,
                            ),
                            filled: true,
                            fillColor: const Color(0xFFF2F3F7),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            border: ob(Colors.transparent, 0),
                            enabledBorder: ob(Colors.transparent, 0),
                            focusedBorder: ob(kGold, 1.4),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ValueListenableBuilder<TextEditingValue>(
                        valueListenable: _ctrl,
                        builder: (c, v, _) {
                          final empty = v.text.trim().isEmpty;
                          return GestureDetector(
                            onTap: empty
                                ? _startRecording
                                : () => _sendText(_ctrl.text),
                            child: Container(
                              width: 46,
                              height: 46,
                              decoration: const BoxDecoration(
                                gradient: kHeaderGradient,
                                shape: BoxShape.circle,
                                border: Border.fromBorderSide(
                                  BorderSide(color: kGoldLight, width: 1.8),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Color(0x662146C7),
                                    blurRadius: 10,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: Icon(
                                empty ? Icons.mic : Icons.send,
                                color: Colors.white,
                                size: 22,
                              ),
                            ),
                          );
                        },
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

// ===================== الالعاب =====================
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

Color shadeColor(Color c, double amt) {
  final hsl = HSLColor.fromColor(c);
  return hsl
      .withLightness((hsl.lightness + amt).clamp(0.0, 1.0).toDouble())
      .toColor();
}

// ---------- عناصر مشتركة ----------
class GameScaffold extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget>? actions;
  const GameScaffold({
    super.key,
    required this.title,
    required this.child,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kNight,
      appBar: iqAppBar(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
        actions: actions,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF0A1B52), Color(0xFF14307F), Color(0xFF0A1B52)],
          ),
        ),
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  const GeoPattern(color: Color(0x14F3D98B), cell: 54),
                  SafeArea(child: child),
                ],
              ),
            ),
            SafeArea(
              top: false,
              child: GameBannerAd(
                adUnitId: kAdsTestMode ? kAdBannerTestId : kAdBannerRealId,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? border;
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = 20,
    this.border,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(0.16),
            Colors.white.withOpacity(0.05),
          ],
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: border ?? kGoldLight.withOpacity(0.55),
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.28),
            blurRadius: 16,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: child,
    );
  }
}

Widget statPill(String text, {Color color = kGoldLight, IconData? icon}) =>
    Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.28),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: color.withOpacity(0.7), width: 1.2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 5),
          ],
          Text(
            text,
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: 14,
            ),
          ),
        ],
      ),
    );

Widget goldButton(String label, VoidCallback? onTap, {IconData? icon}) {
  return Opacity(
    opacity: onTap == null ? 0.5 : 1,
    child: Container(
      height: 52,
      decoration: BoxDecoration(
        gradient: kGoldGradient,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: kGold.withOpacity(0.45),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null) ...[
                  Icon(icon, color: kNight, size: 22),
                  const SizedBox(width: 8),
                ],
                Text(
                  label,
                  style: const TextStyle(
                    color: kNight,
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

Widget glowCircle(String emoji, {double size = 96, Color glow = kGold}) =>
    Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            Colors.white.withOpacity(0.22),
            Colors.white.withOpacity(0.04),
          ],
        ),
        border: Border.all(color: kGoldLight, width: 2),
        boxShadow: [
          BoxShadow(
            color: glow.withOpacity(0.5),
            blurRadius: 26,
            spreadRadius: 2,
          ),
        ],
      ),
      alignment: Alignment.center,
      child: Text(emoji, style: TextStyle(fontSize: size * 0.5)),
    );

// ---------- قصاصات احتفال ----------
class _Particle {
  final double angle;
  final double speed;
  final double size;
  final double spin;
  final Color color;
  _Particle(this.angle, this.speed, this.size, this.spin, this.color);
}

class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({super.key});

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;
  late final List<_Particle> _ps;

  @override
  void initState() {
    super.initState();
    const palette = [
      kGoldLight,
      kGold,
      kTurquoise,
      Colors.white,
      Color(0xFFFF6B6B),
      Color(0xFF6FA8FF),
    ];
    _ps = List.generate(
      80,
      (i) => _Particle(
        -pi + _gRng.nextDouble() * pi, // الى الاعلى
        0.25 + _gRng.nextDouble() * 0.75,
        6 + _gRng.nextDouble() * 8,
        _gRng.nextDouble() * 8 - 4,
        palette[_gRng.nextInt(palette.length)],
      ),
    );
    _c = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    )..forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => CustomPaint(
          size: Size.infinite,
          painter: _ConfettiPainter(_ps, _c.value),
        ),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  final List<_Particle> ps;
  final double t;
  _ConfettiPainter(this.ps, this.t);

  @override
  void paint(Canvas canvas, Size s) {
    final origin = Offset(s.width / 2, s.height * 0.42);
    for (final p in ps) {
      final dx = cos(p.angle) * p.speed * t * s.width * 0.9;
      final dy = sin(p.angle) * p.speed * t * s.height * 0.6 +
          0.85 * t * t * s.height;
      final pos = origin + Offset(dx, dy);
      final op = (1 - t * t).clamp(0.0, 1.0).toDouble();
      canvas.save();
      canvas.translate(pos.dx, pos.dy);
      canvas.rotate(p.spin * t * 3);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: p.size, height: p.size * 0.55),
          const Radius.circular(2),
        ),
        Paint()..color = p.color.withOpacity(op),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter old) => old.t != t;
}

// ---------- بطاقات تبويب الالعاب ----------
class _HallGameDef {
  final String emoji, title, sub, badge;
  final List<Color> colors;
  final Widget Function() screen;
  const _HallGameDef(this.emoji, this.title, this.sub, this.badge, this.colors, this.screen);
}

class GamesTab extends StatefulWidget {
  const GamesTab({super.key});
  @override
  State<GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends State<GamesTab>
    with SingleTickerProviderStateMixin {
  // مُتحكّم حركة واحد للشاشة كلها (نجوم + فقاعات + طفو + لمعان)
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 12),
  )..repeat();

  static final List<_HallGameDef> _games = [
    _HallGameDef('🧠', 'بنك المعلومات', '', '1000 سؤال',
        const [Color(0xFF8E5BFF), Color(0xFF4A22B8)], () => const TriviaScreen()),
    _HallGameDef('❌', 'X - O', '', 'ضد الحاسوب',
        const [Color(0xFF3D8BFF), Color(0xFF1546B8)], () => const TicTacToeScreen()),
    _HallGameDef('🧪', 'فرز المياه', '', 'مراحل',
        const [Color(0xFF14D1B5), Color(0xFF07727F)], () => const WaterSortScreen()),
    _HallGameDef('💍', 'محيبس', '', 'تراثي',
        const [Color(0xFFFF5A52), Color(0xFFA11B2B)], () => const MehibesScreen()),
    _HallGameDef('🎲', 'الدومينو', '', 'جوال/صديق',
        const [Color(0xFF3CC77F), Color(0xFF0F6B45)], () => const DominoScreen()),
    _HallGameDef('🃏', 'البطاقات', '', 'ذاكرة',
        const [Color(0xFFFFA043), Color(0xFFB4501A)], () => const MemoryScreen()),
    _HallGameDef('🎯', 'قاذفة الكرات', '', 'جديد',
        const [Color(0xFFFF5FA8), Color(0xFF9A1E5E)], () => const BubbleShooterScreen()),
    _HallGameDef('🎲', 'السلم والثعبان', '', 'جوال/صديق',
        const [Color(0xFF43E0A0), Color(0xFF0E7A55)], () => const SnakesScreen()),
  ];

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _open(Widget Function() s) {
    Sfx.play(SfxKind.select);
    Navigator.push(context, MaterialPageRoute(builder: (_) => s()))
        .then((_) => GameAds.maybeShow());
  }

  @override
  Widget build(BuildContext context) {
    final name = LocalStore.name.trim();
    return Stack(
      children: [
        // خلفية متدرجة داكنة
        Positioned.fill(
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF0B1650), Color(0xFF2A1670), Color(0xFF4A1F86)],
              ),
            ),
          ),
        ),
        // نجوم وفقاعات (رسم واحد خفيف)
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, __) => CustomPaint(painter: _HallSkyPainter(_c.value)),
              ),
            ),
          ),
        ),
        SafeArea(
          bottom: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              // الترويسة: صورة + اسم + تحية
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2),
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: kGoldGradient,
                    ),
                    child: _HallAvatar(),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'أهلاً بيك' : name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 17,
                              fontWeight: FontWeight.bold),
                        ),
                        const Text('شلونك؟ يلا نلعب 👋',
                            style: TextStyle(color: Colors.white70, fontSize: 12.5)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              // عنوان بتوهج خفيف
              Center(
                child: Text(
                  'الألعاب',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 32,
                    fontWeight: FontWeight.w900,
                    shadows: [
                      Shadow(color: kGoldLight.withOpacity(0.75), blurRadius: 14),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              // بطاقة عريضة: العب مع صديق
              _HallPress(
                onTap: () => _open(() => const ChallengePickerScreen()),
                child: AnimatedBuilder(
                  animation: _c,
                  builder: (_, child) => CustomPaint(
                    foregroundPainter: _HallShine(_c.value, 0.0, 22),
                    child: child,
                  ),
                  child: Container(
                    height: 96,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topRight,
                        end: Alignment.bottomLeft,
                        colors: [Color(0xFFFFC94A), Color(0xFFD98300)],
                      ),
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFFB300).withOpacity(0.45),
                          blurRadius: 14,
                          offset: const Offset(0, 6),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        const Text('🎮', style: TextStyle(fontSize: 46)),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('العب مع صديق',
                                  style: TextStyle(
                                      color: kNight,
                                      fontSize: 21,
                                      fontWeight: FontWeight.w900)),
                              Text('تحدَّ صديقك أونلاين الآن',
                                  style: TextStyle(color: Color(0xFF5A3A00), fontSize: 13)),
                            ],
                          ),
                        ),
                        _badge('أونلاين', dark: true),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              // شبكة الأيقونات المربعة
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: _games.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 12,
                  childAspectRatio: 0.74,
                ),
                itemBuilder: (_, i) => _tile(i),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _badge(String t, {bool dark = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: dark ? kNight.withOpacity(0.85) : Colors.white.withOpacity(0.18),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(t,
            style: TextStyle(
                color: dark ? kGoldLight : Colors.white,
                fontSize: 10.5,
                fontWeight: FontWeight.bold)),
      );

  Widget _tile(int i) {
    final g = _games[i];
    return AnimatedBuilder(
      animation: _c,
      builder: (_, child) {
        // طفو خفيف متفاوت لكل أيقونة
        final dy = sin(_c.value * 2 * pi + i * 0.9) * 3.0;
        return Transform.translate(offset: Offset(0, dy), child: child);
      },
      child: _HallPress(
        onTap: () => _open(g.screen),
        child: Column(
          children: [
            Expanded(
              child: AnimatedBuilder(
                animation: _c,
                builder: (_, child) => CustomPaint(
                  foregroundPainter: _HallShine(_c.value, i * 0.13, 20),
                  child: child,
                ),
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topRight,
                      end: Alignment.bottomLeft,
                      colors: g.colors,
                    ),
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: g.colors.last.withOpacity(0.55),
                        blurRadius: 10,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      // لمعة زجاجية في النصف العلوي
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 0,
                        height: 46,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(20)),
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.white.withOpacity(0.38),
                                Colors.white.withOpacity(0.0),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Center(
                        child: Text(g.emoji, style: const TextStyle(fontSize: 42)),
                      ),
                      Positioned(
                        bottom: 6,
                        left: 0,
                        right: 0,
                        child: Center(child: _badge(g.badge)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              g.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white, fontSize: 13, fontWeight: FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }
}

class _HallAvatar extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final p = LocalStore.photoPath;
    if (p.isNotEmpty && File(p).existsSync()) {
      return CircleAvatar(radius: 24, backgroundImage: FileImage(File(p)));
    }
    return const CircleAvatar(
      radius: 24,
      backgroundColor: kRoyal,
      child: Icon(Icons.person, color: Colors.white),
    );
  }
}

// ضغط للداخل ثم ارتداد نابض
class _HallPress extends StatefulWidget {
  final Widget child;
  final VoidCallback onTap;
  const _HallPress({required this.child, required this.onTap});
  @override
  State<_HallPress> createState() => _HallPressState();
}

class _HallPressState extends State<_HallPress> {
  bool _down = false;
  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _down ? 0.92 : 1.0,
        duration: Duration(milliseconds: _down ? 90 : 320),
        curve: _down ? Curves.easeOut : Curves.elasticOut,
        child: widget.child,
      ),
    );
  }
}

// لمعان يمر كل بضع ثوانٍ فوق الأيقونة
class _HallShine extends CustomPainter {
  final double t, phase;
  final double radius;
  _HallShine(this.t, this.phase, this.radius);
  @override
  void paint(Canvas canvas, Size s) {
    // دورة 12ث؛ اللمعة تظهر خلال 12% فقط من الدورة (~كل 12 ثانية بتأخير مختلف)
    final k = ((t * 3 + phase) % 1.0); // 3 مرات بالدورة = كل ~4 ثوانٍ
    if (k > 0.35) return;
    final p = k / 0.35;
    final x = -s.width * 0.4 + p * s.width * 1.8;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(
        Offset.zero & s, Radius.circular(radius)));
    final path = Path()
      ..moveTo(x, 0)
      ..lineTo(x + s.width * 0.22, 0)
      ..lineTo(x + s.width * 0.22 - s.height * 0.35, s.height)
      ..lineTo(x - s.height * 0.35, s.height)
      ..close();
    canvas.drawPath(path, Paint()..color = Colors.white.withOpacity(0.28));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_HallShine o) => o.t != t;
}

// نجوم ثابتة تومض + فقاعات ضوء صاعدة ببطء
class _HallSkyPainter extends CustomPainter {
  final double t;
  _HallSkyPainter(this.t);
  static final List<List<double>> _stars = () {
    final r = Random(7);
    return List.generate(40, (_) => [r.nextDouble(), r.nextDouble(), 0.6 + r.nextDouble() * 1.4, r.nextDouble()]);
  }();
  static final List<List<double>> _bubbles = () {
    final r = Random(11);
    return List.generate(9, (_) => [r.nextDouble(), r.nextDouble(), 6 + r.nextDouble() * 16]);
  }();

  @override
  void paint(Canvas canvas, Size s) {
    final p = Paint();
    for (final st in _stars) {
      final tw = 0.35 + 0.65 * (0.5 + 0.5 * sin(t * 2 * pi * 2 + st[3] * 6.28));
      p.color = Colors.white.withOpacity(0.55 * tw);
      canvas.drawCircle(Offset(st[0] * s.width, st[1] * s.height), st[2], p);
    }
    for (final b in _bubbles) {
      final y = ((b[1] - t) % 1.0) * (s.height + 40) - 20;
      final x = b[0] * s.width + sin(t * 2 * pi + b[1] * 6) * 8;
      p.color = Colors.white.withOpacity(0.07);
      canvas.drawCircle(Offset(x, y), b[2], p);
      p
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withOpacity(0.16);
      canvas.drawCircle(Offset(x, y), b[2], p);
      p.style = PaintingStyle.fill;
    }
  }

  @override
  bool shouldRepaint(_HallSkyPainter o) => o.t != t;
}

// ---------------------- بنك المعلومات ----------------------
class TriviaQ {
  final String cat;
  final String q;
  final String correct;
  final List<String> options;
  TriviaQ(this.cat, this.q, this.correct, this.options);
}

const List<String> kCatOrder = [
  'عراقيات',
  'جغرافيا',
  'علوم',
  'دين وتاريخ',
  'ثقافة عامة',
  'رياضة',
  'حيوانات',
  'ألغاز وذكاء',
  'أكل وشرب',
  'تكنولوجيا',
  'أمثال',
];

const Map<String, String> kCatEmoji = {
  'عراقيات': '🏺',
  'جغرافيا': '🌍',
  'علوم': '🔬',
  'دين وتاريخ': '🕌',
  'ثقافة عامة': '🎭',
  'رياضة': '⚽',
  'حيوانات': '🦁',
  'ألغاز وذكاء': '🧩',
  'أكل وشرب': '🍽️',
  'تكنولوجيا': '💻',
  'أمثال': '📜',
};

const List<List<Color>> kCatColors = [
  [Color(0xFFD9A441), Color(0xFF8A5A12)],
  [Color(0xFF1E88E5), Color(0xFF0D3A80)],
  [Color(0xFF00B894), Color(0xFF00695C)],
  [Color(0xFF8E44AD), Color(0xFF4A1A6B)],
  [Color(0xFFE17055), Color(0xFF8E2F1B)],
  [Color(0xFF43A047), Color(0xFF1B5E20)],
  [Color(0xFFF39C12), Color(0xFF9A5A00)],
  [Color(0xFF3F51B5), Color(0xFF1A237E)],
  [Color(0xFFE84393), Color(0xFF8E1B55)],
  [Color(0xFF00ACC1), Color(0xFF006064)],
  [Color(0xFF7D6608), Color(0xFF3B2F04)],
];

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

class RingTimerPainter extends CustomPainter {
  final double progress;
  final Color color;
  RingTimerPainter(this.progress, this.color);

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final r = s.width / 2 - 5;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..color = Colors.white.withOpacity(0.15),
    );
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r),
      -pi / 2,
      2 * pi * progress.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(covariant RingTimerPainter old) =>
      old.progress != progress || old.color != color;
}

class TriviaScreen extends StatefulWidget {
  const TriviaScreen({super.key});

  @override
  State<TriviaScreen> createState() => _TriviaScreenState();
}

class _TriviaScreenState extends State<TriviaScreen> {
  static const int _perQ = 15;
  static const int _count = 10;
  static const List<String> _letters = ['أ', 'ب', 'ج', 'د'];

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
  int _streak = 0;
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

  // يجرب كل العناوين ويقبل اول رد ناجح (حتى لو الوسيط لا يعرف الجدول الجديد)
  Future<List> _fetchRows() async {
    final q = {
      'select': 'category,question,correct,wrong1,wrong2,wrong3',
      'active': 'eq.true',
      'limit': '1000',
    };
    for (final base in kApiBaseUrls) {
      try {
        final uri = Uri.parse('$base/rest/v1/${kTablePrefix}questions')
            .replace(queryParameters: q);
        final res = await http.get(uri, headers: {
          'apikey': kApiAnonKey,
          'Authorization': 'Bearer $kApiAnonKey',
        }).timeout(const Duration(seconds: 12));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          final d = jsonDecode(utf8.decode(res.bodyBytes));
          if (d is List && d.isNotEmpty) return d;
        }
      } catch (_) {}
    }
    return [];
  }

  Future<void> _init({bool retry = false}) async {
    if (retry) setState(() => _loading = true);
    _best = await GameStore.getInt('trivia_best');
    final bank = <List<String>>[];
    final rows = await _fetchRows();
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
      final cat = (m['category'] ?? 'عام').toString().trim();
      bank.add([cat.isEmpty ? 'عام' : cat, q, c, ...w]);
    }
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

  void _start(String cat) {
    _cat = cat;
    final pool = cat == 'الكل'
        ? [..._bank]
        : _bank.where((b) => b[0] == cat).toList();
    if (pool.isEmpty) return;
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
      _streak = 0;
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
    Sfx.play(ok ? SfxKind.good : SfxKind.bad);
    setState(() {
      _picked = idx;
      if (ok) {
        _streak++;
        _score += 10 + _left + (_streak >= 3 ? 5 : 0);
        _right++;
      } else {
        _streak = 0;
      }
    });
    Future.delayed(const Duration(milliseconds: 1500), _next);
  }

  Future<void> _next() async {
    if (!mounted) return;
    if (_i + 1 >= _round.length) {
      if (_score > _best) {
        _best = _score;
        await GameStore.setInt('trivia_best', _best);
      }
      if (!mounted) return;
      Sfx.play(_right >= 6 ? SfxKind.win : SfxKind.round);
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

  // ----- القائمة: اختيار الفئة -----
  Widget _catTile(String name, int count, List<Color> colors, String emoji) {
    return GestureDetector(
      onTap: () => _start(name),
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: colors,
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kGoldLight.withOpacity(0.8), width: 1.3),
          boxShadow: [
            BoxShadow(
              color: colors.last.withOpacity(0.5),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 34)),
            const SizedBox(height: 4),
            Text(
              name,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 15,
              ),
            ),
            Text(
              '$count سؤال',
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  Widget _menu() {
    final counts = <String, int>{};
    for (final b in _bank) {
      counts[b[0]] = (counts[b[0]] ?? 0) + 1;
    }
    final cats = <String>[
      ...kCatOrder.where((c) => counts.containsKey(c)),
      ...counts.keys.where((c) => !kCatOrder.contains(c)),
    ];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        Center(child: glowCircle('🧠', size: 92)),
        const SizedBox(height: 10),
        const Center(
          child: Text(
            'بنك المعلومات',
            style: TextStyle(
              fontSize: 28,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(height: 4),
        const Center(
          child: Text(
            '10 أسئلة، 15 ثانية لكل سؤال، وكل ما أجبت أسرع زادت نقاطك',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ),
        const SizedBox(height: 12),
        Center(child: statPill('أعلى نتيجة: $_best', icon: Icons.emoji_events)),
        const SizedBox(height: 16),
        GestureDetector(
          onTap: () => _start('الكل'),
          child: Container(
            height: 70,
            decoration: BoxDecoration(
              gradient: kGoldGradient,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: kGold.withOpacity(0.5),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text('🎯', style: TextStyle(fontSize: 32)),
                const SizedBox(width: 10),
                Text(
                  'كل الفئات (${_bank.length} سؤال)',
                  style: const TextStyle(
                    color: kNight,
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Align(
          alignment: Alignment.centerRight,
          child: Text(
            'أو اختر فئة:',
            style: TextStyle(
              color: kGoldLight,
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
        ),
        const SizedBox(height: 10),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 3,
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 0.95,
          children: [
            for (int k = 0; k < cats.length; k++)
              _catTile(
                cats[k],
                counts[cats[k]] ?? 0,
                kCatColors[k % kCatColors.length],
                kCatEmoji[cats[k]] ?? '❓',
              ),
          ],
        ),
        if (!_fromServer) ...[
          const SizedBox(height: 16),
          GlassCard(
            child: Column(
              children: [
                const Text(
                  'تعذر تحميل الأسئلة من الخادم، فتظهر أسئلة قليلة محفوظة بالتطبيق. تأكد من الإنترنت وأن جدول الأسئلة موجود في Supabase.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
                const SizedBox(height: 8),
                TextButton.icon(
                  onPressed: () => _init(retry: true),
                  icon: const Icon(Icons.refresh, color: kGoldLight),
                  label: const Text(
                    'إعادة المحاولة',
                    style: TextStyle(color: kGoldLight),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ----- شاشة السؤال -----
  Widget _quiz() {
    final q = _round[_i];
    final low = _left <= 5;
    final timerColor = _left > 9
        ? kTurquoise
        : (_left > 5 ? const Color(0xFFFFB300) : const Color(0xFFFF5252));
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
      children: [
        Row(
          children: [
            statPill('${_score}', icon: Icons.star_rounded),
            const SizedBox(width: 8),
            if (_streak >= 2)
              statPill('x$_streak', color: const Color(0xFFFF9F43), icon: Icons.local_fire_department),
            const Spacer(),
            SizedBox(
              width: 58,
              height: 58,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  CustomPaint(
                    size: const Size(58, 58),
                    painter: RingTimerPainter(_left / _perQ, timerColor),
                  ),
                  Text(
                    '$_left',
                    style: TextStyle(
                      color: low ? const Color(0xFFFF5252) : Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            for (int k = 0; k < _round.length; k++)
              Expanded(
                child: Container(
                  height: 6,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: k < _i
                        ? kGoldLight
                        : (k == _i ? kTurquoise : Colors.white24),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        GlassCard(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(kCatEmoji[q.cat] ?? '❓', style: const TextStyle(fontSize: 22)),
                  const SizedBox(width: 6),
                  Text(
                    q.cat,
                    style: const TextStyle(color: kGoldLight, fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${_i + 1} / ${_round.length}',
                    style: const TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                q.q,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  height: 1.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (int k = 0; k < q.options.length; k++) _optionBtn(q, k),
      ],
    );
  }

  Widget _optionBtn(TriviaQ q, int k) {
    final isCorrect = q.options[k] == q.correct;
    final revealed = _picked != null;
    final isWrongPick = revealed && k == _picked && !isCorrect;
    final showRight = revealed && isCorrect;

    List<Color> colors = [
      Colors.white.withOpacity(0.14),
      Colors.white.withOpacity(0.05),
    ];
    Color border = kGoldLight.withOpacity(0.5);
    if (showRight) {
      colors = const [Color(0xFF1FBF75), Color(0xFF0B7A48)];
      border = const Color(0xFF7DFFB8);
    } else if (isWrongPick) {
      colors = const [Color(0xFFE53935), Color(0xFF8E1B1B)];
      border = const Color(0xFFFF9E9E);
    }

    Widget btn = AnimatedScale(
      scale: showRight ? 1.03 : 1,
      duration: const Duration(milliseconds: 250),
      child: Container(
        margin: const EdgeInsets.only(bottom: 11),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: 1.6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.25),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: revealed ? null : () => _answer(k),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 12),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: (showRight || isWrongPick) ? null : kGoldGradient,
                      color: (showRight || isWrongPick) ? Colors.white : null,
                    ),
                    alignment: Alignment.center,
                    child: showRight
                        ? const Icon(Icons.check_rounded, color: Color(0xFF0B7A48), size: 24)
                        : (isWrongPick
                            ? const Icon(Icons.close_rounded, color: Color(0xFF8E1B1B), size: 24)
                            : Text(
                                _letters[k],
                                style: const TextStyle(
                                  color: kNight,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 17,
                                ),
                              )),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      q.options[k],
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );

    if (isWrongPick) {
      btn = TweenAnimationBuilder<double>(
        key: ValueKey('shake$_i$k'),
        tween: Tween(begin: 0.0, end: 1.0),
        duration: const Duration(milliseconds: 450),
        builder: (_, t, child) => Transform.translate(
          offset: Offset(sin(t * pi * 6) * 9 * (1 - t), 0),
          child: child,
        ),
        child: btn,
      );
    }
    return btn;
  }

  // ----- النتيجة -----
  Widget _resultView() {
    final stars = _right >= 9 ? 3 : (_right >= 6 ? 2 : (_right >= 3 ? 1 : 0));
    final isBest = _score >= _best && _score > 0;
    final msg = _right >= 9
        ? 'أسطورة! معلوماتك خرافية 🔥'
        : (_right >= 6 ? 'عاشت ايدك، نتيجة حلوة 👏' : (_right >= 3 ? 'مو سيئ، كمل وتتحسن 💪' : 'لا تيأس، جرّب مرة ثانية 😄'));
    return Stack(
      children: [
        ListView(
          padding: const EdgeInsets.all(22),
          children: [
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (int s = 0; s < 3; s++)
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0.0, end: s < stars ? 1.0 : 0.0),
                    duration: Duration(milliseconds: 500 + s * 300),
                    curve: Curves.elasticOut,
                    builder: (_, v, __) => Transform.scale(
                      scale: 0.6 + v * 0.5,
                      child: Icon(
                        Icons.star_rounded,
                        size: s == 1 ? 96 : 76,
                        color: s < stars ? kGoldLight : Colors.white24,
                        shadows: s < stars
                            ? [Shadow(color: kGold.withOpacity(0.9), blurRadius: 20)]
                            : null,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Center(
              child: Text(
                msg,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 18),
            GlassCard(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _resStat('الإجابات الصحيحة', '$_right / ${_round.length}'),
                  Container(width: 1, height: 40, color: Colors.white24),
                  _resStat('النقاط', '$_score'),
                ],
              ),
            ),
            if (isBest)
              const Padding(
                padding: EdgeInsets.only(top: 14),
                child: Center(
                  child: Text(
                    '🎉 هذي أعلى نتيجة وصلتلها!',
                    style: TextStyle(fontWeight: FontWeight.bold, color: kTurquoise, fontSize: 16),
                  ),
                ),
              ),
            const SizedBox(height: 26),
            goldButton('العب مرة ثانية', () => _start(_cat), icon: Icons.replay),
            const SizedBox(height: 10),
            TextButton(
              onPressed: () => setState(() {
                _started = false;
                _finished = false;
              }),
              child: const Text(
                'تغيير الفئة',
                style: TextStyle(color: kGoldLight, fontSize: 16),
              ),
            ),
          ],
        ),
        if (_right >= 6) const Positioned.fill(child: ConfettiBurst()),
      ],
    );
  }

  Widget _resStat(String label, String value) => Column(
        children: [
          Text(
            value,
            style: const TextStyle(
              color: kGoldLight,
              fontSize: 26,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      );

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_loading) {
      body = const Center(child: CircularProgressIndicator(color: kGoldLight));
    } else if (!_started) {
      body = _menu();
    } else if (_finished) {
      body = _resultView();
    } else {
      body = _quiz();
    }
    return GameScaffold(title: 'بنك المعلومات', child: body);
  }
}
// ---------- AdMob Banner (الألعاب) ----------
// معرّفات وحدة البانر: الحقيقي لحسابك، والاختباري الرسمي من Google
const String kAdBannerRealId = 'ca-app-pub-7799109754295450/4948210238';
const String kAdBannerTestId = 'ca-app-pub-3940256099942544/6300978111';
// اجعلها true لتجربة بانر اختباري (يظهر عليه Test Ad) دون المساس بحسابك
const bool kAdsTestMode = true;
// يعرض سبب فشل الاعلان تحت الزر اثناء التجربة. اجعلها false قبل النشر
const bool kShowAdErrors = true;
// معرفات الاعلان البيني (كامل الشاشة): اترك الحقيقي فارغاً حتى تنشئ وحدة Interstitial في AdMob
const String kAdInterstitialRealId =
    'ca-app-pub-7799109754295450/9332417611';
const String kAdInterstitialTestId = 'ca-app-pub-3940256099942544/1033173712';

class GameBannerAd extends StatefulWidget {
  final String adUnitId;
  const GameBannerAd({super.key, required this.adUnitId});
  @override
  State<GameBannerAd> createState() => _GameBannerAdState();
}

class _GameBannerAdState extends State<GameBannerAd> {
  BannerAd? _bannerAd;
  bool _isLoaded = false;
  bool _started = false;
  String _status = 'جاري تحميل الاعلان...';

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _loadAd();
  }

  Future<void> _loadAd() async {
    // بانر بعرض الشاشة، واذا تعذر نرجع للحجم الثابت
    final w = MediaQuery.of(context).size.width.truncate();
    AdSize size = AdSize.banner;
    try {
      final adaptive =
          await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(w);
      if (adaptive != null) size = adaptive;
    } catch (_) {}
    if (!mounted) return;
    final ad = BannerAd(
      adUnitId: widget.adUnitId,
      size: size,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _isLoaded = true);
        },
        onAdFailedToLoad: (failed, err) {
          failed.dispose();
          if (mounted) {
            setState(() {
              _bannerAd = null;
              _isLoaded = false;
              _status = 'تعذر تحميل الاعلان (رمز ${err.code}): ${err.message}';
            });
          }
        },
      ),
    );
    _bannerAd = ad;
    ad.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_isLoaded || _bannerAd == null) {
      if (!kShowAdErrors) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        child: Text(
          _status,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 11, color: Colors.grey),
        ),
      );
    }
    return Container(
      alignment: Alignment.center,
      width: _bannerAd!.size.width.toDouble(),
      height: _bannerAd!.size.height.toDouble(),
      child: AdWidget(ad: _bannerAd!),
    );
  }
}
// ---------------------- اعلانات الألعاب (بيني + موافقة UMP) ----------------------
class GameAds {
  static InterstitialAd? _interstitial;
  static bool _loading = false;
  static DateTime _lastShown = DateTime.fromMillisecondsSinceEpoch(0);

  static String get _id =>
      kAdsTestMode ? kAdInterstitialTestId : kAdInterstitialRealId;

  static void loadInterstitial() {
    final id = _id;
    if (id.isEmpty || _interstitial != null || _loading) return;
    _loading = true;
    InterstitialAd.load(
      adUnitId: id,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loading = false;
          _interstitial = ad;
          ad.fullScreenContentCallback = FullScreenContentCallback(
            onAdDismissedFullScreenContent: (ad) {
              ad.dispose();
              _interstitial = null;
              loadInterstitial();
            },
            onAdFailedToShowFullScreenContent: (ad, _) {
              ad.dispose();
              _interstitial = null;
              loadInterstitial();
            },
          );
        },
        onAdFailedToLoad: (_) {
          _loading = false;
          Future.delayed(const Duration(minutes: 2), loadInterstitial);
        },
      ),
    );
  }

  // عرض اعلان بيني عند الخروج من لعبة (بحد ادنى 90 ثانية بين الاعلانات)
  static Future<void> maybeShow() async {
    if (_interstitial == null) return;
    if (DateTime.now().difference(_lastShown) < const Duration(seconds: 90)) {
      return;
    }
    final ad = _interstitial;
    _interstitial = null;
    _lastShown = DateTime.now();
    try {
      await ad!.show();
    } catch (_) {
      ad?.dispose();
      loadInterstitial();
    }
  }
}

// الموافقة الاعلانية UMP (GDPR) — تظهر تلقائياً لجمهور أوروبا فقط
class Ads {
  // تهيئة الإعلانات: موافقة UMP ثم SDK ثم تحميل الإعلان البيني
  static Future<void> bootstrap() async {
    try {
      await _consent();
    } catch (_) {}
    await MobileAds.instance.initialize();
    GameAds.loadInterstitial();
  }

  static Future<void> _consent() async {
    final c = Completer<void>();
    ConsentInformation.instance.requestConsentInfoUpdate(
      ConsentRequestParameters(),
      () async {
        try {
          await ConsentForm.loadAndShowConsentFormIfRequired((FormError? e) {});
        } catch (_) {}
        if (!c.isCompleted) c.complete();
      },
      (FormError e) {
        if (!c.isCompleted) c.complete();
      },
    );
    return c.future.timeout(const Duration(seconds: 20), onTimeout: () {});
  }

  // خيارات خصوصية الإعلانات (متطلب من قوقل عند وجوبه)
  static Future<void> showPrivacyOptions() async {
    try {
      await ConsentForm.showPrivacyOptionsForm((FormError? e) {});
    } catch (_) {}
  }
}

// ---------------------- الخدمات ----------------------

class ServicesBrandBar extends StatelessWidget {
  const ServicesBrandBar({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        gradient: kGoldGradient,
        boxShadow: [
          BoxShadow(
              color: Color(0x66000000), blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.auto_awesome, size: 16, color: kNight),
          const SizedBox(width: 8),
          Text(
            'خدمات شلونكم',
            style: const TextStyle(
              color: kNight,
              fontSize: 18,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.auto_awesome, size: 16, color: kNight),
        ],
      ),
    );
  }
}

class ServicesTab extends StatelessWidget {
  const ServicesTab({super.key});

  static const List<String> _names = [
    'حاسبة', 'حاسبة العمر', 'اتجاه القبلة', 'مواقيت الصلاة',
    'التقويم الهجري', 'سعر الصرف', 'الطقس', 'المترجم',
    'برجك اليوم', 'ملاحظاتي', 'قرعة', 'حاسبة الحب', 'خرائط العراق',
  ];

  static const List<IconData> _icons = [
    Icons.calculate, Icons.cake_outlined, Icons.explore, Icons.mosque,
    Icons.calendar_month, Icons.currency_exchange, Icons.wb_sunny_outlined,
    Icons.translate, Icons.auto_awesome, Icons.sticky_note_2_outlined,
    Icons.casino_outlined, Icons.favorite_outline, Icons.map_outlined,
  ];

  static const List<List<Color>> _colors = [
    [Color(0xFF5B8DEF), Color(0xFF2D5BB9)],
    [Color(0xFFFF7EB3), Color(0xFFC94277)],
    [Color(0xFF5CD69A), Color(0xFF1F8A5B)],
    [Color(0xFF4ECDC4), Color(0xFF1B8A85)],
    [Color(0xFF8E9EF3), Color(0xFF4353B8)],
    [Color(0xFFFFB56B), Color(0xFFD97B29)],
    [Color(0xFF6EC6FF), Color(0xFF2A72C9)],
    [Color(0xFFB388FF), Color(0xFF6A3FC9)],
    [Color(0xFFF3D98B), Color(0xFFB8912A)],
    [Color(0xFFFFE57F), Color(0xFFC9A91E)],
    [Color(0xFFFF8A80), Color(0xFFD0433A)],
    [Color(0xFFFF9EBB), Color(0xFFD4487B)],
    [Color(0xFF6FCF97), Color(0xFF219653)],
  ];

  void _open(BuildContext c, int i) {
    Sfx.play(SfxKind.select);
    if (i == _names.indexOf('خرائط العراق')) {
      _launchIraqMaps(c);
      return;
    }
    final screens = <Widget>[
      const CalcToolScreen(),
      const AgeToolScreen(),
      const QiblaToolScreen(),
      const PrayerToolScreen(),
      const HijriToolScreen(),
      const ExchangeToolScreen(),
      const WeatherToolScreen(),
      const TranslatorToolScreen(),
      const HoroscopeToolScreen(),
      const NotesToolScreen(),
      const DrawToolScreen(),
      const LoveToolScreen(),
    ];
    Navigator.push(c, MaterialPageRoute(builder: (_) => screens[i]))
        .then((_) => GameAds.maybeShow());
  }

  // خرائط العراق: تفتح تطبيق الخرائط على الهاتف (بدون تحميل خرائط داخل التطبيق)
  Future<void> _launchIraqMaps(BuildContext c) async {
    try {
      final ok = await launchUrl(
        Uri.parse('geo:33.3152,44.3661?z=6'),
        mode: LaunchMode.externalApplication,
      );
      if (!ok) throw Exception('geo_unsupported');
    } catch (_) {
      try {
        await launchUrl(
          Uri.parse('https://www.google.com/maps/place/Iraq'),
          mode: LaunchMode.externalApplication,
        );
      } catch (_) {
        if (c.mounted) {
          ScaffoldMessenger.of(c).showSnackBar(
            const SnackBar(content: Text('لا يوجد تطبيق خرائط على الهاتف')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF9F8F3), Color(0xFFEEF1F8)],
        ),
      ),
      child: Column(
        children: [
          const ServicesBrandBar(),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 0.92,
              ),
              itemCount: _names.length,
              itemBuilder: (c, i) {
                final col = _colors[i];
                return GestureDetector(
                  onTap: () => _open(c, i),
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                            color: col[1].withOpacity(0.55),
                            blurRadius: 10,
                            offset: const Offset(0, 5)),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Container(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [col[0], col[1]],
                              ),
                            ),
                          ),
                          Positioned(
                            top: -20,
                            right: -20,
                            child: Icon(_icons[i],
                                size: 84,
                                color: Colors.white.withOpacity(0.16)),
                          ),
                          Positioned(
                            top: 0,
                            left: 0,
                            right: 0,
                            child: Container(
                              height: 30,
                              decoration: const BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0x33FFFFFF),
                                    Color(0x00FFFFFF)
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Container(
                                  width: 46,
                                  height: 46,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.22),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                        color:
                                            Colors.white.withOpacity(0.45),
                                        width: 1.2),
                                  ),
                                  child: Icon(_icons[i],
                                      color: Colors.white, size: 26),
                                ),
                                const SizedBox(height: 8),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 4),
                                  child: Text(
                                    _names[i],
                                    textAlign: TextAlign.center,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w900,
                                      fontSize: 13,
                                      shadows: [
                                        Shadow(
                                            color: Color(0x66000000),
                                            blurRadius: 3,
                                            offset: Offset(0, 2)),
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
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ---------- حاسبة ----------

class _CalcParser {
  final String s;
  int i = 0;
  _CalcParser(this.s);
  double? parse() => _expr();
  double? _expr() {
    double? v = _term();
    while (i < s.length && (s[i] == '+' || s[i] == '-')) {
      final op = s[i++];
      final r = _term();
      if (r == null || v == null) return null;
      v = op == '+' ? v! + r : v! - r;
    }
    return v;
  }

  double? _term() {
    double? v = _num();
    while (i < s.length && (s[i] == '*' || s[i] == '/')) {
      final op = s[i++];
      final r = _num();
      if (r == null || v == null) return null;
      if (op == '/' && r == 0) return null;
      v = op == '*' ? v! * r : v! / r;
    }
    return v;
  }

  double? _num() {
    if (i < s.length && (s[i] == '-' || s[i] == '+')) {
      final neg = s[i] == '-';
      i++;
      final v = _num();
      if (v == null) return null;
      return neg ? -v : v;
    }
    final start = i;
    while (i < s.length &&
        (s.codeUnitAt(i) >= 48 && s.codeUnitAt(i) <= 57 || s[i] == '.')) {
      i++;
    }
    if (start == i) return null;
    return double.tryParse(s.substring(start, i));
  }
}

class CalcToolScreen extends StatefulWidget {
  const CalcToolScreen({super.key});
  @override
  State<CalcToolScreen> createState() => _CalcToolScreenState();
}

class _CalcToolScreenState extends State<CalcToolScreen> {
  String _expr = '';
  String _result = '';

  void _press(String t) {
    setState(() {
      if (t == 'C') {
        _expr = '';
        _result = '';
        return;
      }
      if (t == '⌫') {
        if (_expr.isNotEmpty) _expr = _expr.substring(0, _expr.length - 1);
        return;
      }
      if (t == '=') {
        _result = _eval(_expr);
        return;
      }
      _expr += t;
      _result = '';
    });
  }

  String _eval(String e) {
    if (e.trim().isEmpty) return '';
    final p = _CalcParser(e.replaceAll('×', '*').replaceAll('÷', '/'));
    final v = p.parse();
    if (v == null || p.i < p.s.length || v.isNaN || v.isInfinite) return 'خطأ';
    final r = v.roundToDouble();
    if ((v - r).abs() < 1e-10) return r.toInt().toString();
    return v
        .toStringAsFixed(6)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
  }

  Widget _key(String t, {String kind = 'num'}) {
    Color bg;
    Color fg;
    switch (kind) {
      case 'op':
        bg = const Color(0x33F3D98B);
        fg = const Color(0xFFF3D98B);
        break;
      case 'danger':
        bg = const Color(0x40FF6B6B);
        fg = const Color(0xFFFF8A80);
        break;
      case 'eq':
        bg = kGold;
        fg = kNight;
        break;
      default:
        bg = const Color(0x22FFFFFF);
        fg = Colors.white;
    }
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(18),
          elevation: 4,
          shadowColor: const Color(0x66000000),
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              Sfx.play(SfxKind.select);
              _press(t);
            },
            child: Container(
              height: 62,
              alignment: Alignment.center,
              child: Text(
                t,
                style: TextStyle(
                  color: fg,
                  fontSize: 23,
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'حاسبة',
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0x33FFFFFF), Color(0x11FFFFFF)],
                ),
                borderRadius: BorderRadius.circular(22),
                border:
                    Border.all(color: const Color(0x40F3D98B), width: 1.2),
                boxShadow: const [
                  BoxShadow(
                      color: Color(0x55000000),
                      blurRadius: 12,
                      offset: Offset(0, 6)),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _expr.isEmpty ? '0' : _expr,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 24),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0x26F3D98B),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _result.isEmpty ? '‏' : _result,
                      style: const TextStyle(
                        color: Color(0xFFF3D98B),
                        fontSize: 36,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            Row(children: [
              _key('C', kind: 'danger'),
              _key('⌫', kind: 'op'),
              _key('÷', kind: 'op'),
              _key('×', kind: 'op'),
            ]),
            Row(children: [
              _key('7'), _key('8'), _key('9'), _key('-', kind: 'op')
            ]),
            Row(children: [
              _key('4'), _key('5'), _key('6'), _key('+', kind: 'op')
            ]),
            Row(children: [
              _key('1'), _key('2'), _key('3'), _key('=', kind: 'eq')
            ]),
            Row(children: [_key('0'), _key('00'), _key('.')]),
          ],
        ),
      ),
    );
  }
}

// ---------- حاسبة العمر ----------

class AgeToolScreen extends StatefulWidget {
  const AgeToolScreen({super.key});
  @override
  State<AgeToolScreen> createState() => _AgeToolScreenState();
}

class _AgeToolScreenState extends State<AgeToolScreen> {
  DateTime? _birth;

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime(2000, 1, 1),
      firstDate: DateTime(1930),
      lastDate: DateTime.now(),
      builder: (c, child) => Theme(
        data: Theme.of(c)
            .copyWith(colorScheme: const ColorScheme.light(primary: kRoyal)),
        child: child!,
      ),
    );
    if (d != null) setState(() => _birth = d);
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    int? years, months, days;
    int totalDays = 0;
    int nextDays = 0;
    String bornDay = '';
    if (_birth != null) {
      final b = _birth!;
      years = now.year - b.year;
      months = now.month - b.month;
      days = now.day - b.day;
      if (days < 0) {
        months--;
        days += DateTime(now.year, now.month, 0).day;
      }
      if (months < 0) {
        years--;
        months += 12;
      }
      totalDays = now.difference(b).inDays;
      final next = DateTime(now.year, b.month, b.day);
      final nextDate =
          next.isBefore(now) ? DateTime(now.year + 1, b.month, b.day) : next;
      nextDays = nextDate.difference(now).inDays;
      const daysAr = [
        'الاثنين', 'الثلاثاء', 'الاربعاء', 'الخميس', 'الجمعة', 'السبت', 'الاحد'
      ];
      bornDay = daysAr[b.weekday - 1];
    }

    Widget card(String label, String value) => Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0x22FFFFFF),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(
            children: [
              Text(value,
                  style: const TextStyle(
                      color: Color(0xFFF3D98B),
                      fontSize: 30,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(label,
                  style: const TextStyle(color: Colors.white70, fontSize: 14)),
            ],
          ),
        );

    return GameScaffold(
      title: 'حاسبة العمر',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Material(
            color: kGold,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: _pick,
              child: Container(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.cake, color: kNight),
                    const SizedBox(width: 10),
                    Text(
                      _birth == null
                          ? 'اختر تاريخ ميلادك'
                          : 'تاريخ الميلاد: ${_birth!.year}/${_birth!.month}/${_birth!.day}',
                      style: const TextStyle(
                          color: kNight,
                          fontWeight: FontWeight.w900,
                          fontSize: 16),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (_birth != null) ...[
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(child: card('سنة', '$years')),
                Expanded(child: card('شهر', '$months')),
                Expanded(child: card('يوم', '$days')),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  _row('⏳ إجمالي أيام حياتك', '$totalDays يوم'),
                  _row('🗓️ وُلدت يوم', bornDay),
                  _row('🎂 عيد ميلادك القادم بعد', '$nextDays يوم'),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label,
              style: const TextStyle(color: Colors.white70, fontSize: 15)),
          Text(value,
              style: const TextStyle(
                  color: Color(0xFFF3D98B),
                  fontWeight: FontWeight.w800,
                  fontSize: 15)),
        ],
      ),
    );
  }
}


// ---------- اتجاه القبلة ----------

double _qiblaBearing(double lat, double lng) {
  const kLat = 21.4224779, kLng = 39.8261836;
  final phiK = kLat * pi / 180, lamK = kLng * pi / 180;
  final phi = lat * pi / 180, lam = lng * pi / 180;
  final dl = lamK - lam;
  final y = sin(dl);
  final x = cos(phi) * tan(phiK) - sin(phi) * cos(dl);
  return (atan2(y, x) * 180 / pi + 360) % 360;
}

class QiblaToolScreen extends StatefulWidget {
  const QiblaToolScreen({super.key});
  @override
  State<QiblaToolScreen> createState() => _QiblaToolScreenState();
}

class _QiblaToolScreenState extends State<QiblaToolScreen> {
  StreamSubscription<CompassEvent>? _sub;
  double _heading = 0;
  double? _qibla;
  String? _err;

  @override
  void initState() {
    super.initState();
    _sub = FlutterCompass.events?.listen((e) {
      if (mounted && e.heading != null) setState(() => _heading = e.heading!);
    });
    _locate();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _locate() async {
    try {
      final pos = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() => _qibla = _qiblaBearing(pos.latitude, pos.longitude));
    } catch (_) {
      if (!mounted) return;
      setState(() =>
          _err = 'تعذر تحديد موقعك — اسمح بالوصول للموقع ثم أعد المحاولة');
    }
  }

  @override
  Widget build(BuildContext context) {
    final diff = _qibla == null ? 999.0 : (_qibla! - _heading + 360) % 360;
    final aligned = diff < 6 || diff > 354;
    return GameScaffold(
      title: 'اتجاه القبلة',
      actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _locate),
      ],
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_err != null)
              Padding(
                padding: const EdgeInsets.all(20),
                child: Text(_err!,
                    textAlign: TextAlign.center,
                    style:
                        const TextStyle(color: Colors.white70, fontSize: 16)),
              )
            else ...[
              Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: const Color(0xFFF3D98B).withOpacity(0.25),
                        blurRadius: 40,
                        spreadRadius: 6),
                  ],
                ),
                child: Transform.rotate(
                  angle: -_heading * pi / 180,
                  child: CustomPaint(
                    size: const Size(300, 300),
                    painter: _QiblaPainter(_qibla ?? 0),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              if (_qibla != null) ...[
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                  decoration: BoxDecoration(
                    color: aligned
                        ? Colors.green.withOpacity(0.25)
                        : const Color(0x22FFFFFF),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: aligned
                          ? Colors.greenAccent
                          : const Color(0x40F3D98B),
                      width: 1.2,
                    ),
                  ),
                  child: Text(
                    aligned
                        ? '\u{1F54B} أنت الآن باتجاه القبلة'
                        : 'در الهاتف حتى يشير السهم الذهبي الى الكعبة',
                    style: TextStyle(
                      color: aligned ? Colors.greenAccent : Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'اتجاه القبلة: ${_qibla!.round()}° من الشمال',
                  style: const TextStyle(
                      color: Color(0xFFF3D98B),
                      fontSize: 14,
                      fontWeight: FontWeight.w700),
                ),
              ] else
                const CircularProgressIndicator(color: Color(0xFFF3D98B)),
            ],
          ],
        ),
      ),
    );
  }
}

class _QiblaPainter extends CustomPainter {
  final double qibla;
  _QiblaPainter(this.qibla);

  @override
  void paint(Canvas canvas, Size size) {
    final c = Offset(size.width / 2, size.height / 2);
    final r = size.width / 2 - 10;

    final ring = Paint()
      ..shader = const SweepGradient(colors: [
        Color(0xFF14307F),
        Color(0xFF1F49B8),
        Color(0xFF2A5AD9),
        Color(0xFF14307F),
        Color(0xFF1F49B8),
        Color(0xFF14307F),
      ]).createShader(Rect.fromCircle(center: c, radius: r));
    canvas.drawCircle(c, r, ring);

    canvas.drawCircle(
        c,
        r,
        Paint()
          ..color = const Color(0xFFF3D98B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3);
    canvas.drawCircle(
        c,
        r - 14,
        Paint()
          ..color = const Color(0x40F3D98B)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);

    for (int a = 0; a < 360; a += 15) {
      final rad = a * pi / 180 - pi / 2;
      final major = a % 90 == 0;
      final len = major ? 14.0 : 7.0;
      canvas.drawLine(
          Offset(c.dx + cos(rad) * (r - len), c.dy + sin(rad) * (r - len)),
          Offset(c.dx + cos(rad) * (r - 2), c.dy + sin(rad) * (r - 2)),
          Paint()
            ..color = major
                ? const Color(0x99F3D98B)
                : const Color(0x66FFFFFF)
            ..strokeWidth = major ? 3 : 1.5);
    }

    void label(String txt, double ang, Color col, double fs) {
      final tp = TextPainter(
        text: TextSpan(
            text: txt,
            style: TextStyle(
                color: col, fontSize: fs, fontWeight: FontWeight.w900)),
        textDirection: TextDirection.rtl,
      )..layout();
      final rad = ang * pi / 180 - pi / 2;
      tp.paint(
        canvas,
        Offset(
          c.dx + cos(rad) * (r - 32) - tp.width / 2,
          c.dy + sin(rad) * (r - 32) - tp.height / 2,
        ),
      );
    }

    label('ش', 0, const Color(0xFFF3D98B), 16);
    label('ج', 90, Colors.white70, 13);
    label('ق', 180, Colors.white70, 13);
    label('غ', 270, Colors.white70, 13);

    if (qibla > 0) {
      final qrad = qibla * pi / 180 - pi / 2;
      final tipDist = r - 54;
      final tip =
          Offset(c.dx + cos(qrad) * tipDist, c.dy + sin(qrad) * tipDist);

      canvas.drawCircle(tip, 16, Paint()..color = const Color(0x33FFFFFF));

      final needle = Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [const Color(0xFFFFE9B0), const Color(0xFFE6B143)],
        ).createShader(Rect.fromPoints(c, tip));
      final path = Path()
        ..moveTo(
            c.dx + cos(qrad + pi / 2) * 9, c.dy + sin(qrad + pi / 2) * 9)
        ..lineTo(
            c.dx + cos(qrad - pi / 2) * 9, c.dy + sin(qrad - pi / 2) * 9)
        ..lineTo(tip.dx, tip.dy)
        ..close();
      canvas.drawPath(path, needle);

      final kp = TextPainter(
        text: const TextSpan(
            text: '\u{1F54B}', style: TextStyle(fontSize: 22)),
        textDirection: TextDirection.rtl,
      )..layout();
      kp.paint(
          canvas, Offset(tip.dx - kp.width / 2, tip.dy - kp.height / 2));
    }

    canvas.drawCircle(c, 7, Paint()..color = const Color(0xFFF3D98B));
    canvas.drawCircle(c, 4, Paint()..color = kNight);
  }

  @override
  bool shouldRepaint(covariant _QiblaPainter old) => old.qibla != qibla;
}

// ---------- مواقيت الصلاة ----------

class PrayerToolScreen extends StatefulWidget {
  const PrayerToolScreen({super.key});
  @override
  State<PrayerToolScreen> createState() => _PrayerToolScreenState();
}

class _PrayerToolScreenState extends State<PrayerToolScreen> {
  bool _loading = true;
  String? _err;
  List<List<dynamic>> _times = [];
  String _hijri = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _fmt(DateTime t) {
    final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
    final ap = t.hour < 12 ? 'ص' : 'م';
    return '$h12:${t.minute.toString().padLeft(2, '0')} $ap';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final pos = await Geolocator.getCurrentPosition();
      final coords = Coordinates(pos.latitude, pos.longitude);
      final params = CalculationMethod.muslim_world_league.getParameters();
      final now = DateTime.now();
      final pt = PrayerTimes(coords, DateComponents.from(now), params);
      final list = <List<dynamic>>[
        ['الفجر', pt.fajr, Icons.dark_mode_outlined],
        ['الشروق', pt.sunrise, Icons.wb_twilight],
        ['الظهر', pt.dhuhr, Icons.wb_sunny],
        ['العصر', pt.asr, Icons.filter_drama],
        ['المغرب', pt.maghrib, Icons.brightness_4_outlined],
        ['العشاء', pt.isha, Icons.nights_stay_outlined],
      ];
      const hMonths = [
        'محرم', 'صفر', 'ربيع الاول', 'ربيع الاخر', 'جمادى الأولى', 'جمادى الاخرة',
        'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'
      ];
      final h = HijriCalendar.fromDate(now);
      if (!mounted) return;
      setState(() {
        _hijri = '${h.hDay} ${hMonths[h.hMonth - 1]} ${h.hYear}هـ';
        _times = list;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _err = 'تعذر حساب المواقيت — تأكد من السماح بالوصول للموقع';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    int nextIdx = -1;
    for (int i = 0; i < _times.length; i++) {
      if ((_times[i][1] as DateTime).isAfter(now)) {
        nextIdx = i;
        break;
      }
    }
    return GameScaffold(
      title: 'مواقيت الصلاة',
      actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
      ],
      child: _loading
          ? const Center(
              child:
                  CircularProgressIndicator(color: Color(0xFFF3D98B)))
          : _err != null
              ? Center(
                  child: Text(_err!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 16)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: kGoldGradient,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        _hijri,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                            color: kNight,
                            fontWeight: FontWeight.w900,
                            fontSize: 15),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ..._times.asMap().entries.map((e) {
                      final i = e.key;
                      final isNext = i == nextIdx;
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: isNext
                              ? const Color(0x40F3D98B)
                              : const Color(0x22FFFFFF),
                          borderRadius: BorderRadius.circular(14),
                          border: isNext
                              ? Border.all(
                                  color: const Color(0xFFF3D98B),
                                  width: 1.5)
                              : null,
                        ),
                        child: Row(
                          children: [
                            Icon(e.value[2] as IconData,
                                color: isNext
                                    ? const Color(0xFFF3D98B)
                                    : Colors.white70,
                                size: 22),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${e.value[0]}${isNext ? '  (الصلاة القادمة)' : ''}',
                                style: TextStyle(
                                  color: isNext
                                      ? const Color(0xFFF3D98B)
                                      : Colors.white,
                                  fontWeight: FontWeight.w800,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            Text(
                              _fmt(e.value[1] as DateTime),
                              style: TextStyle(
                                color: isNext
                                    ? const Color(0xFFF3D98B)
                                    : Colors.white70,
                                fontWeight: FontWeight.w800,
                                fontSize: 16,
                              ),
                            ),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
    );
  }
}


// ---------- التقويم الهجري ----------

class HijriToolScreen extends StatefulWidget {
  const HijriToolScreen({super.key});
  @override
  State<HijriToolScreen> createState() => _HijriToolScreenState();
}

class _HijriToolScreenState extends State<HijriToolScreen> {
  DateTime? _picked;

  static const hMonths = [
    'محرم', 'صفر', 'ربيع الاول', 'ربيع الاخر', 'جمادى الأولى', 'جمادى الاخرة',
    'رجب', 'شعبان', 'رمضان', 'شوال', 'ذو القعدة', 'ذو الحجة'
  ];

  String _hOf(DateTime d) {
    final h = HijriCalendar.fromDate(d);
    return '${h.hDay} ${hMonths[h.hMonth - 1]} ${h.hYear}هـ';
  }

  Future<void> _pick() async {
    final d = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(1930),
      lastDate: DateTime(2075),
      builder: (c, child) => Theme(
        data: Theme.of(c)
            .copyWith(colorScheme: const ColorScheme.light(primary: kRoyal)),
        child: child!,
      ),
    );
    if (d != null) setState(() => _picked = d);
  }

  @override
  Widget build(BuildContext context) {
    const gMonths = [
      'كانون الثاني', 'شباط', 'آذار', 'نيسان', 'ايار', 'حزيران',
      'تموز', 'آب', 'ايلول', 'تشرين الأول', 'تشرين الثاني', 'كانون الأول'
    ];
    const daysAr = [
      'الاثنين', 'الثلاثاء', 'الاربعاء', 'الخميس', 'الجمعة', 'السبت', 'الاحد'
    ];
    final now = DateTime.now();
    return GameScaffold(
      title: 'التقويم الهجري',
      actions: [
        IconButton(icon: const Icon(Icons.event), onPressed: _pick),
      ],
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: kGoldGradient,
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              children: [
                Text(daysAr[now.weekday - 1],
                    style: const TextStyle(
                        color: kNight,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text(_hOf(now),
                    style: const TextStyle(
                        color: kNight,
                        fontSize: 24,
                        fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text('${now.day} ${gMonths[now.month - 1]} ${now.year}م',
                    style: const TextStyle(color: kNight, fontSize: 15)),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (_picked != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Text('التاريخ الذي اخترته',
                      style: TextStyle(color: Colors.white70, fontSize: 14)),
                  const SizedBox(height: 6),
                  Text(_hOf(_picked!),
                      style: const TextStyle(
                          color: Color(0xFFF3D98B),
                          fontSize: 20,
                          fontWeight: FontWeight.w900)),
                ],
              ),
            )
          else
            const Center(
              child: Text('اضغط أيقونة التقويم بالأعلى لتحويل أي تاريخ',
                  style: TextStyle(color: Colors.white60, fontSize: 14)),
            ),
        ],
      ),
    );
  }
}

// ---------- سعر الصرف ----------

class ExchangeToolScreen extends StatefulWidget {
  const ExchangeToolScreen({super.key});
  @override
  State<ExchangeToolScreen> createState() => _ExchangeToolScreenState();
}

class _ExchangeToolScreenState extends State<ExchangeToolScreen> {
  bool _loading = true;
  String? _err;
  Map<String, double> _rates = {};
  final _usdCtrl = TextEditingController();
  final _iqdCtrl = TextEditingController();
  bool _lockUsd = false, _lockIqd = false;

  static const names = {
    'IQD': 'الدينار العراقي',
    'SAR': 'الريال السعودي',
    'AED': 'الدرهم الاماراتي',
    'EUR': 'اليورو',
    'GBP': 'الجنيه الاسترليني',
    'TRY': 'الليرة التركية',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final r = await http
          .get(Uri.parse('https://open.er-api.com/v6/latest/USD'))
          .timeout(const Duration(seconds: 15));
      final d = jsonDecode(r.body);
      if (d['result'] != 'success') throw Exception();
      final rates = (d['rates'] as Map)
          .map((k, v) => MapEntry(k.toString(), (v as num).toDouble()));
      if (!mounted) return;
      setState(() {
        _rates = rates;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _err = 'تعذر جلب الأسعار — تحقق من اتصالك بالانترنت';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'سعر الصرف',
      actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
      ],
      child: _loading
          ? const Center(
              child:
                  CircularProgressIndicator(color: Color(0xFFF3D98B)))
          : _err != null
              ? Center(
                  child: Text(_err!,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 16)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: kGoldGradient,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          const Text('💵 1 دولار أمريكي =',
                              style:
                                  TextStyle(color: kNight, fontSize: 15)),
                          const SizedBox(height: 4),
                          Text(
                            '${(_rates['IQD'] ?? 0).toStringAsFixed(0)} دينار عراقي',
                            style: const TextStyle(
                                color: kNight,
                                fontSize: 26,
                                fontWeight: FontWeight.w900),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: const Color(0x22FFFFFF),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(
                        children: [
                          TextField(
                            controller: _usdCtrl,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              labelText: 'دولار أمريكي',
                              labelStyle:
                                  TextStyle(color: Colors.white60),
                              enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(
                                      color: Colors.white24)),
                              prefixIcon: Icon(Icons.attach_money,
                                  color: Color(0xFFF3D98B)),
                            ),
                            onChanged: (v) {
                              if (_lockIqd) return;
                              _lockUsd = true;
                              final usd = double.tryParse(v) ?? 0;
                              _iqdCtrl.text = _rates['IQD'] == null
                                  ? ''
                                  : (usd * _rates['IQD']!)
                                      .round()
                                      .toString();
                              _lockUsd = false;
                            },
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _iqdCtrl,
                            keyboardType: TextInputType.number,
                            style: const TextStyle(color: Colors.white),
                            decoration: const InputDecoration(
                              labelText: 'دينار عراقي',
                              labelStyle:
                                  TextStyle(color: Colors.white60),
                              enabledBorder: OutlineInputBorder(
                                  borderSide: BorderSide(
                                      color: Colors.white24)),
                              prefixIcon: Icon(Icons.currency_exchange,
                                  color: Color(0xFFF3D98B)),
                            ),
                            onChanged: (v) {
                              if (_lockUsd) return;
                              _lockIqd = true;
                              final iqd = double.tryParse(v) ?? 0;
                              _usdCtrl.text = _rates['IQD'] == null ||
                                      _rates['IQD']! == 0
                                  ? ''
                                  : (iqd / _rates['IQD']!)
                                      .toStringAsFixed(2);
                              _lockIqd = false;
                            },
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ...names.entries.map((e) {
                      final rate = _rates[e.key];
                      if (rate == null) return const SizedBox.shrink();
                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: const Color(0x22FFFFFF),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(e.value,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 15)),
                            ),
                            Text(
                                '1\$ = ${rate.toStringAsFixed(rate < 10 ? 4 : 0)}',
                                style: const TextStyle(
                                    color: Color(0xFFF3D98B),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15)),
                          ],
                        ),
                      );
                    }),
                  ],
                ),
    );
  }
}

// ---------- الطقس ----------

class WeatherToolScreen extends StatefulWidget {
  const WeatherToolScreen({super.key});
  @override
  State<WeatherToolScreen> createState() => _WeatherToolScreenState();
}

class _WeatherToolScreenState extends State<WeatherToolScreen> {
  bool _loading = true;
  String? _err;
  String _city = '';
  Map<String, dynamic>? _d;

  @override
  void initState() {
    super.initState();
    _load();
  }

  String _wc(int code) {
    if (code == 0) return '☀️ صافي';
    if (code <= 2) return '⛅ غائم جزئياً';
    if (code == 3) return '☁️ غائم';
    if (code == 45 || code == 48) return '🌫️ ضباب';
    if (code >= 51 && code <= 57) return '🌦️ رذاذ';
    if (code >= 61 && code <= 67) return '🌧️ ممطر';
    if (code >= 71 && code <= 77) return '❄️ ثلوج';
    if (code >= 80 && code <= 82) return '🌧️ زخات';
    if (code == 85 || code == 86) return '🌨️ ثلوج خفيفة';
    if (code >= 95) return '⛈️ عاصفة رعدية';
    return '🌤️';
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _err = null;
    });
    try {
      final pos = await Geolocator.getCurrentPosition(
          locationSettings:
              const LocationSettings(accuracy: LocationAccuracy.low));
      try {
        final gr = await http
            .get(Uri.parse('https://api.bigdatacloud.net/data/reverse-geocode-client'
                '?latitude=${pos.latitude.toStringAsFixed(4)}'
                '&longitude=${pos.longitude.toStringAsFixed(4)}'
                '&localityLanguage=ar'))
            .timeout(const Duration(seconds: 8));
        final gd = jsonDecode(gr.body);
        _city = (gd['city'] ?? gd['locality'] ?? gd['principalSubdivision'] ?? '')
            .toString()
            .trim();
      } catch (_) {
        _city = '';
      }
      final url = 'https://api.open-meteo.com/v1/forecast'
          '?latitude=${pos.latitude.toStringAsFixed(4)}'
          '&longitude=${pos.longitude.toStringAsFixed(4)}'
          '&current=temperature_2m,relative_humidity_2m,weather_code,wind_speed_10m'
          '&daily=weather_code,temperature_2m_max,temperature_2m_min'
          '&timezone=auto&forecast_days=5';
      final r = await http
          .get(Uri.parse(url), headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 20));
      final d = jsonDecode(r.body) as Map<String, dynamic>;
      if (!d.containsKey('current')) throw Exception();
      if (!mounted) return;
      setState(() {
        _d = d;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _err = 'تعذر جلب حالة الطقس — تأكد من تفعيل الموقع والاتصال';
        _loading = false;
      });
    }
  }

  String _dayName(String iso) {
    const days = [
      'الاثنين', 'الثلاثاء', 'الاربعاء', 'الخميس', 'الجمعة', 'السبت', 'الاحد'
    ];
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    return days[dt.weekday - 1];
  }

  @override
  Widget build(BuildContext context) {
    final cur = _d?['current'] as Map<String, dynamic>?;
    final daily = _d?['daily'] as Map<String, dynamic>?;
    return GameScaffold(
      title: 'الطقس',
      actions: [
        IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
      ],
      child: _loading
          ? const Center(
              child: CircularProgressIndicator(color: Color(0xFFF3D98B)))
          : _err != null
              ? Center(
                  child: Text(_err!,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 16)))
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        gradient: kGoldGradient,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Column(
                        children: [
                          if (_city.isNotEmpty) ...[
                            Text('الطقس في $_city',
                                style: const TextStyle(
                                    color: kNight,
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900)),
                            const SizedBox(height: 4),
                          ],
                          Text(_wc((cur!['weather_code'] as num).toInt()),
                              style: const TextStyle(
                                  color: kNight,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text(
                              '${(cur['temperature_2m'] as num).toStringAsFixed(0)}°',
                              style: const TextStyle(
                                  color: kNight,
                                  fontSize: 52,
                                  fontWeight: FontWeight.w900)),
                          const SizedBox(height: 6),
                          Text(
                              '💧 رطوبة ${(cur['relative_humidity_2m'] as num).toStringAsFixed(0)}%   🌬️ ريح ${(cur['wind_speed_10m'] as num).toStringAsFixed(0)} كم/س',
                              style: const TextStyle(
                                  color: kNight,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    ...List.generate(
                      (daily?['time'] as List? ?? []).length,
                      (i) {
                        final codes = daily!['weather_code'] as List;
                        final maxT = daily['temperature_2m_max'] as List;
                        final minT = daily['temperature_2m_min'] as List;
                        return Container(
                          margin: const EdgeInsets.only(bottom: 10),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 16, vertical: 12),
                          decoration: BoxDecoration(
                            color: const Color(0x22FFFFFF),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  i == 0 ? 'اليوم' : _dayName(
                                      (daily['time'] as List)[i].toString()),
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15),
                                ),
                              ),
                              Text(_wc((codes[i] as num).toInt()),
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 13)),
                              const SizedBox(width: 12),
                              Text(
                                  '${(maxT[i] as num).toStringAsFixed(0)}° / ${(minT[i] as num).toStringAsFixed(0)}°',
                                  style: const TextStyle(
                                      color: Color(0xFFF3D98B),
                                      fontWeight: FontWeight.w800,
                                      fontSize: 15)),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
    );
  }
}

// ---------- المترجم ----------

class TranslatorToolScreen extends StatefulWidget {
  const TranslatorToolScreen({super.key});
  @override
  State<TranslatorToolScreen> createState() => _TranslatorToolScreenState();
}

class _TranslatorToolScreenState extends State<TranslatorToolScreen> {
  static const List<String> _codes = [
    'ar', 'en', 'tr', 'fa', 'fr', 'de', 'ru', 'es', 'zh-CN'
  ];
  static const Map<String, String> _names = {
    'ar': 'العربية', 'en': 'الانكليزية', 'tr': 'التركية',
    'fa': 'الفارسية', 'fr': 'الفرنسية', 'de': 'الالمانية',
    'ru': 'الروسية', 'es': 'الاسبانية', 'zh-CN': 'الصينية',
  };

  String _from = 'ar';
  String _to = 'en';
  bool _busy = false;
  String _out = '';
  final _inCtrl = TextEditingController();

  Future<void> _go() async {
    final text = _inCtrl.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _out = '';
    });
    try {
      final url = 'https://translate.googleapis.com/translate_a/single'
          '?client=gtx&sl=$_from&tl=$_to&dt=t&q=${Uri.encodeComponent(text)}';
      final r = await http.get(Uri.parse(url), headers: {
        'User-Agent': 'Mozilla/5.0',
      }).timeout(const Duration(seconds: 20));
      final d = jsonDecode(r.body);
      final segs = (d[0] as List)
          .map((p) => (p as List)[0].toString())
          .join();
      if (!mounted) return;
      setState(() {
        _out = segs;
        _busy = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _out = '';
        _busy = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر الترجمة — تحقق من الاتصال')),
      );
    }
  }

  DropdownButtonFormField<String> _dd(String value, void Function(String) on) {
    return DropdownButtonFormField<String>(
      value: value,
      dropdownColor: const Color(0xFF14307F),
      iconEnabledColor: const Color(0xFFF3D98B),
      decoration: InputDecoration(
        filled: true,
        fillColor: const Color(0x22FFFFFF),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
      style: const TextStyle(color: Colors.white, fontSize: 15),
      items: _codes
          .map((c) => DropdownMenuItem(
                value: c,
                child: Text(_names[c]!,
                    style: const TextStyle(color: Colors.white)),
              ))
          .toList(),
      onChanged: (v) {
        if (v != null) on(v);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'المترجم',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(child: _dd(_from, (v) => setState(() => _from = v))),
              IconButton(
                onPressed: () => setState(() {
                  final t = _from;
                  _from = _to;
                  _to = t;
                  final txt = _inCtrl.text;
                  _inCtrl.text = _out;
                  _out = txt;
                }),
                icon: const Icon(Icons.swap_horiz,
                    color: Color(0xFFF3D98B), size: 28),
              ),
              Expanded(child: _dd(_to, (v) => setState(() => _to = v))),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _inCtrl,
            maxLines: 4,
            style: const TextStyle(color: Colors.white, fontSize: 16),
            decoration: InputDecoration(
              hintText: 'اكتب النص هنا...',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: const Color(0x22FFFFFF),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Material(
            color: kGold,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _go,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                alignment: Alignment.center,
                child: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: kNight))
                    : const Text('ترجم',
                        style: TextStyle(
                            color: kNight,
                            fontWeight: FontWeight.w900,
                            fontSize: 16)),
              ),
            ),
          ),
          if (_out.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_out,
                      style: const TextStyle(
                          color: Color(0xFFF3D98B),
                          fontSize: 17,
                          fontWeight: FontWeight.w700)),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: _out));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم النسخ ✅')),
                      );
                    },
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.copy,
                            size: 14, color: Colors.white54),
                        SizedBox(width: 6),
                        Text('نسخ',
                            style: TextStyle(
                                color: Colors.white54, fontSize: 12)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- برجك اليوم ----------

class HoroscopeToolScreen extends StatelessWidget {
  const HoroscopeToolScreen({super.key});

  static const List<List<String>> _signs = [
    ['الحمل', '♈'], ['الثور', '♉'], ['الجوزاء', '♊'], ['السرطان', '♋'],
    ['الاسد', '♌'], ['العذراء', '♍'], ['الميزان', '♎'], ['العقرب', '♏'],
    ['القوس', '♐'], ['الجدي', '♑'], ['الدلو', '♒'], ['الحوت', '♓'],
  ];

  static const List<String> _pool = [
    'سوف تصلك أخبار سارة قبل نهاية اليوم.',
    'سوف تنجح في خطوة كنت تخشى القيام بها.',
    'سوف تظهر لديك فرصة جديدة هذا الأسبوع.',
    'سوف تلتقي بشخص تفيدك كلماته كثيراً.',
    'سوف تستقر أمورك المالية تدريجياً.',
    'سوف تحصل على دعم غير متوقع من حولك.',
    'سوف تجد حلاً لمشكلة ظنتها معقدة.',
    'سوف يخبرك شخص عزيز بخبر يسعدك.',
    'سوف يأتي يومك مليئاً بالطاقة والنشاط.',
    'سوف تفتح لك أبواباً كانت موصدة.',
    'سوف تشعر بالطمأنينة بعد قلق مؤقت.',
    'سوف تحصد نتيجة جيدة من تعبك السابق.',
    'سوف يظهر شخص يساندك في قرارك.',
    'سوف تكون كلماتك اليوم مؤثرة على من حولك.',
    'سوف تنال تقديراً من لم تتوقعه.',
    'سوف تسير خططك بشكل أفضل من المتوقع.',
    'سوف تصل إليك مفاجأة جميلة قريباً.',
    'سوف تحل خلافات قديمة ويأتي الصلح.',
    'سوف يرفق بك الحظ في خطوتك القادمة.',
    'سوف تكتشف موهبة لديك لم تنتبه لها.',
    'سوف تعود علاقة قديمة بصفحة جديدة.',
    'سوف تتحقق أمنية صغيرة تحلم بها.',
    'سوف تغمرك لحظات فرح غير متوقعة.',
    'سوف يفتح الله لك باباً لم تكن تحسبه.',
  ];

  void _show(BuildContext c, int idx) {
    final now = DateTime.now();
    final dayOfYear = now.difference(DateTime(now.year, 1, 1)).inDays;
    final msg = _pool[(dayOfYear + idx * 5) % _pool.length];
    showDialog(
      context: c,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF14307F),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_signs[idx][1],
                style: const TextStyle(fontSize: 30, color: kGold)),
            const SizedBox(width: 8),
            Text('برج ${_signs[idx][0]}',
                style: const TextStyle(
                    color: kGold, fontWeight: FontWeight.w900)),
          ],
        ),
        content: Text(
          msg,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white, fontSize: 16, height: 1.6),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('تم',
                style: TextStyle(
                    color: Color(0xFFF3D98B),
                    fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'برجك اليوم',
      child: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 12,
          crossAxisSpacing: 12,
          childAspectRatio: 1.0,
        ),
        itemCount: _signs.length,
        itemBuilder: (c, i) => GestureDetector(
          onTap: () => _show(c, i),
          child: Container(
            decoration: BoxDecoration(
              color: const Color(0x22FFFFFF),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x33F3D98B)),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(_signs[i][1],
                    style: const TextStyle(
                        fontSize: 30, color: Color(0xFFF3D98B))),
                const SizedBox(height: 6),
                Text(_signs[i][0],
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 13)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------- ملاحظاتي ----------

class NotesToolScreen extends StatefulWidget {
  const NotesToolScreen({super.key});
  @override
  State<NotesToolScreen> createState() => _NotesToolScreenState();
}

class _NotesToolScreenState extends State<NotesToolScreen> {
  List<Map<String, dynamic>> _notes = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sp = await SharedPreferences.getInstance();
    final raw = sp.getString('iq_notes_list');
    if (!mounted) return;
    try {
      final list = raw == null
          ? <dynamic>[]
          : (jsonDecode(raw) as List).toList();
      setState(() => _notes = list
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList());
    } catch (_) {
      setState(() => _notes = []);
    }
  }

  Future<void> _save() async {
    final sp = await SharedPreferences.getInstance();
    await sp.setString('iq_notes_list', jsonEncode(_notes));
  }

  Future<void> _editNote([int? index]) async {
    final ctrl = TextEditingController(
        text: index == null ? '' : _notes[index]['t'].toString());
    final res = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: const Color(0xFF14307F),
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(index == null ? 'ملاحظة جديدة' : 'تعديل الملاحظة',
            style: const TextStyle(
                color: kGold, fontWeight: FontWeight.w900)),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'اكتب ملاحظتك...',
            hintStyle: TextStyle(color: Colors.white38),
          ),
        ),
        actions: [
          if (index != null)
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('حذف',
                  style: TextStyle(color: Colors.redAccent)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('حفظ',
                style: TextStyle(
                    color: Color(0xFFF3D98B),
                    fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (res == null) return;
    setState(() {
      if (res == false && index != null) {
        _notes.removeAt(index);
      } else if (res == true) {
        final text = ctrl.text.trim();
        if (text.isEmpty) return;
        if (index == null) {
          _notes.insert(0, {'t': text, 'd': DateTime.now().toIso8601String()});
        } else {
          _notes[index] = {'t': text, 'd': _notes[index]['d']};
        }
      }
    });
    await _save();
  }

  String _fmtDate(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return '';
    return '${dt.year}/${dt.month}/${dt.day} - ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'ملاحظاتي',
      actions: [
        IconButton(icon: const Icon(Icons.add), onPressed: () => _editNote()),
      ],
      child: _notes.isEmpty
          ? const Center(
              child: Text('لا توجد ملاحظات بعد',
                  style: TextStyle(color: Colors.white54, fontSize: 16)))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _notes.length,
              itemBuilder: (c, i) => GestureDetector(
                onTap: () => _editNote(i),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0x22FFFFFF),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: const Color(0x33F3D98B)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_notes[i]['t'].toString(),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white, fontSize: 15, height: 1.5)),
                      const SizedBox(height: 6),
                      Text(_fmtDate(_notes[i]['d'].toString()),
                          style: const TextStyle(
                              color: Colors.white38, fontSize: 11)),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

// ---------- قرعة ----------

class DrawToolScreen extends StatefulWidget {
  const DrawToolScreen({super.key});
  @override
  State<DrawToolScreen> createState() => _DrawToolScreenState();
}

class _DrawToolScreenState extends State<DrawToolScreen> {
  final _namesCtrl = TextEditingController();
  bool _running = false;
  String _display = '';
  String? _winner;

  Future<void> _draw() async {
    final names = _namesCtrl.text
        .split('\n')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (names.length < 2 || _running) {
      if (names.length < 2) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('اكتب اسمين على الأقل، كل اسم بسطر')));
      }
      return;
    }
    setState(() {
      _running = true;
      _winner = null;
    });
    final r = Random(DateTime.now().microsecondsSinceEpoch);
    for (int i = 0; i < 12; i++) {
      await Future.delayed(const Duration(milliseconds: 90));
      if (!mounted) return;
      setState(() => _display = names[r.nextInt(names.length)]);
    }
    final w = names[r.nextInt(names.length)];
    setState(() {
      _display = w;
      _winner = w;
      _running = false;
    });
    Sfx.play(SfxKind.select);
  }

  @override
  Widget build(BuildContext context) {
    return GameScaffold(
      title: 'قرعة',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _namesCtrl,
            maxLines: 6,
            style: const TextStyle(color: Colors.white),
            decoration: InputDecoration(
              hintText: 'اكتب اسم المشاركين، كل اسم بسطر',
              hintStyle: const TextStyle(color: Colors.white38),
              filled: true,
              fillColor: const Color(0x22FFFFFF),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Material(
            color: kGold,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _draw,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                alignment: Alignment.center,
                child: Text(_running ? '...جرى القرعة' : 'اسحب الفائز 🎉',
                    style: const TextStyle(
                        color: kNight,
                        fontWeight: FontWeight.w900,
                        fontSize: 16)),
              ),
            ),
          ),
          if (_display.isNotEmpty) ...[
            const SizedBox(height: 20),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: _winner != null ? kGoldGradient : null,
                color: _winner != null
                    ? null
                    : const Color(0x22FFFFFF),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Text(_winner != null ? 'النتيجة 🎉' : _display,
                      style: TextStyle(
                          color: _winner != null ? kNight : Colors.white70,
                          fontSize: 14,
                          fontWeight: FontWeight.w700)),
                  if (_winner != null) ...[
                    const SizedBox(height: 8),
                    Text(_winner!,
                        style: const TextStyle(
                            color: kNight,
                            fontSize: 30,
                            fontWeight: FontWeight.w900)),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------- حاسبة الحب ----------

class LoveToolScreen extends StatefulWidget {
  const LoveToolScreen({super.key});
  @override
  State<LoveToolScreen> createState() => _LoveToolScreenState();
}

class _LoveToolScreenState extends State<LoveToolScreen> {
  final _aCtrl = TextEditingController();
  final _bCtrl = TextEditingController();
  int? _pct;
  String _msg = '';

  void _calc() {
    final a = _aCtrl.text.trim().toLowerCase();
    final b = _bCtrl.text.trim().toLowerCase();
    if (a.isEmpty || b.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('اكتب الاسمين اولاً')));
      return;
    }
    final pair = (a.compareTo(b) <= 0 ? a + b : b + a);
    int h = 7;
    for (final cu in pair.codeUnits) {
      h = (h * 31 + cu) % 100003;
    }
    setState(() {
      _pct = h % 101;
      if (_pct! >= 80) {
        _msg = 'تطابق رائع! ❤️‍🔥';
      } else if (_pct! >= 60) {
        _msg = 'توافق جيد جداً 💕';
      } else if (_pct! >= 40) {
        _msg = 'احتمالات معقولة 💫';
      } else {
        _msg = 'تحتاجون عمل فريق 😉';
      }
    });
    Sfx.play(SfxKind.select);
  }

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController c, String hint) => TextField(
          controller: c,
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(color: Colors.white38),
            filled: true,
            fillColor: const Color(0x22FFFFFF),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide.none,
            ),
          ),
        );
    return GameScaffold(
      title: 'حاسبة الحب',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Center(
              child: Text('💗',
                  style: TextStyle(fontSize: 56))),
          const SizedBox(height: 16),
          field(_aCtrl, 'اسم الشخص الأول'),
          const SizedBox(height: 10),
          const Center(
              child: Icon(Icons.favorite,
                  color: Color(0xFFF3D98B), size: 26)),
          const SizedBox(height: 10),
          field(_bCtrl, 'اسم الشخص الثاني'),
          const SizedBox(height: 16),
          Material(
            color: kGold,
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: _calc,
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                alignment: Alignment.center,
                child: const Text('احسب التوافق',
                    style: TextStyle(
                        color: kNight,
                        fontWeight: FontWeight.w900,
                        fontSize: 16)),
              ),
            ),
          ),
          if (_pct != null) ...[
            const SizedBox(height: 22),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: kGoldGradient,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                children: [
                  Text('$_pct%',
                      style: const TextStyle(
                          color: kNight,
                          fontSize: 44,
                          fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Text(_msg,
                      style: const TextStyle(
                          color: kNight,
                          fontSize: 17,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            const Center(
              child: Text('للترفيه فقط 😄',
                  style: TextStyle(color: Colors.white38, fontSize: 12)),
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------- X - O ----------------------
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

class _XoGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final glow = Paint()
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..color = kGold.withOpacity(0.35)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    final line = Paint()
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round
      ..shader = const LinearGradient(
        colors: [kGoldLight, kGold, kGoldDeep],
      ).createShader(Offset.zero & s);
    final c = s.width / 3;
    final m = s.width * 0.05;
    for (int k = 1; k <= 2; k++) {
      final v1 = Offset(c * k, m);
      final v2 = Offset(c * k, s.height - m);
      final h1 = Offset(m, c * k);
      final h2 = Offset(s.width - m, c * k);
      canvas.drawLine(v1, v2, glow);
      canvas.drawLine(h1, h2, glow);
      canvas.drawLine(v1, v2, line);
      canvas.drawLine(h1, h2, line);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _MarkPainter extends CustomPainter {
  final bool isX;
  final double t;
  _MarkPainter(this.isX, this.t);

  @override
  void paint(Canvas canvas, Size s) {
    final c = Offset(s.width / 2, s.height / 2);
    final r = s.width * 0.27;
    final col = isX ? kGoldLight : kTurquoise;
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 16
      ..strokeCap = StrokeCap.round
      ..color = (isX ? kGold : kTurquoise).withOpacity(0.55)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    final main = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: isX
            ? const [kGoldLight, kGold]
            : const [Color(0xFF7FFFE9), kTurquoise],
      ).createShader(Rect.fromCircle(center: c, radius: r * 1.4));
    if (isX) {
      final a1 = c + Offset(-r, -r);
      final b1 = c + Offset(r, r);
      final a2 = c + Offset(r, -r);
      final b2 = c + Offset(-r, r);
      final p1 = (t * 2).clamp(0.0, 1.0).toDouble();
      final p2 = (t * 2 - 1).clamp(0.0, 1.0).toDouble();
      if (p1 > 0) {
        final e = Offset.lerp(a1, b1, p1)!;
        canvas.drawLine(a1, e, glow);
        canvas.drawLine(a1, e, main);
      }
      if (p2 > 0) {
        final e = Offset.lerp(a2, b2, p2)!;
        canvas.drawLine(a2, e, glow);
        canvas.drawLine(a2, e, main);
      }
    } else {
      final rect = Rect.fromCircle(center: c, radius: r * 1.08);
      canvas.drawArc(rect, -pi / 2, 2 * pi * t, false, glow);
      canvas.drawArc(rect, -pi / 2, 2 * pi * t, false, main);
    }
    // لمعة صغيرة
    if (t > 0.9) {
      canvas.drawCircle(
        c + Offset(-r * 0.5, -r * 0.6),
        3,
        Paint()..color = col.withOpacity(0.9),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MarkPainter old) => old.t != t;
}

class _WinLinePainter extends CustomPainter {
  final List<int> win;
  final double t;
  _WinLinePainter(this.win, this.t);

  @override
  void paint(Canvas canvas, Size s) {
    final cell = s.width / 3;
    Offset cen(int i) => Offset((i % 3 + 0.5) * cell, (i ~/ 3 + 0.5) * cell);
    final a = cen(win[0]);
    final b = cen(win[2]);
    final dir = (b - a) / (b - a).distance;
    final p0 = a - dir * (cell * 0.32);
    final p1 = b + dir * (cell * 0.32);
    final e = Offset.lerp(p0, p1, t)!;
    canvas.drawLine(
      p0,
      e,
      Paint()
        ..strokeWidth = 18
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withOpacity(0.5)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawLine(
      p0,
      e,
      Paint()
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _WinLinePainter old) => old.t != t;
}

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
  bool _over = false;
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
      _over = false;
      _locked = false;
      _msg = _compStarts ? 'الحاسوب يبدأ...' : 'دورك، انت X';
    });
    if (_compStarts) {
      _locked = true;
      Future.delayed(const Duration(milliseconds: 600), _compMove);
    }
  }

  void _finish() {
    final r = _result(_b);
    if (r == '') return;
    _locked = true;
    _over = true;
    _win = [];
    if (r == 'X' || r == 'O') {
      for (final l in _kLines) {
        if (_b[l[0]] == r && _b[l[1]] == r && _b[l[2]] == r) _win = l;
      }
    }
    if (r == 'X') {
      _wins++;
      _msg = '🎉 فزت! عاشت ايدك';
      Sfx.play(SfxKind.win);
    } else if (r == 'O') {
      _losses++;
      _msg = 'الحاسوب فاز... حاول مرة ثانية';
      Sfx.play(SfxKind.lose);
    } else {
      _draws++;
      _msg = 'تعادل 🤝';
      Sfx.play(SfxKind.draw);
    }
  }

  void _compMove() {
    if (!mounted) return;
    if (_result(_b) != '') return;
    final m = _pickMove();
    Sfx.play(SfxKind.pop);
    setState(() {
      _b[m] = 'O';
      _locked = false;
      _finish();
      if (!_locked) _msg = 'دورك، انت X';
    });
  }

  void _tap(int i) {
    if (_locked || _b[i] != '') return;
    Sfx.play(SfxKind.tap);
    setState(() {
      _b[i] = 'X';
      _finish();
      if (!_locked) _msg = 'الحاسوب يفكر...';
    });
    if (!_locked) {
      _locked = true;
      Future.delayed(const Duration(milliseconds: 650), _compMove);
    }
  }

  Widget _mark(int i) {
    final v = _b[i];
    if (v == '') return const SizedBox.expand();
    return TweenAnimationBuilder<double>(
      key: ValueKey('mk$i$v'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOut,
      builder: (_, t, __) => CustomPaint(
        size: Size.infinite,
        painter: _MarkPainter(v == 'X', t),
      ),
    );
  }

  Widget _board() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E2A6E), Color(0xFF071642)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: kGoldLight, width: 2.2),
        boxShadow: [
          BoxShadow(
            color: kGold.withOpacity(0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (ctx, c) {
            final cell = c.maxWidth / 3;
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _XoGridPainter())),
                for (int i = 0; i < 9; i++)
                  Positioned(
                    left: (i % 3) * cell,
                    top: (i ~/ 3) * cell,
                    width: cell,
                    height: cell,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _tap(i),
                      child: _mark(i),
                    ),
                  ),
                if (_win.length == 3)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey('win${_win.join()}'),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 550),
                        builder: (_, t, __) => CustomPaint(
                          painter: _WinLinePainter(_win, t),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _player(String label, String mark, int wins, bool active, Color col) {
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              col.withOpacity(active ? 0.35 : 0.12),
              col.withOpacity(active ? 0.15 : 0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? col : Colors.white24,
            width: active ? 2 : 1,
          ),
          boxShadow: active
              ? [BoxShadow(color: col.withOpacity(0.45), blurRadius: 14)]
              : null,
        ),
        child: Column(
          children: [
            Text(
              mark,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: col,
              ),
            ),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            const SizedBox(height: 2),
            Text(
              '$wins',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _levelBtn(String label, bool on, VoidCallback tap) {
    return Expanded(
      child: GestureDetector(
        onTap: tap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            gradient: on ? kGoldGradient : null,
            color: on ? null : Colors.white10,
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: on ? kNight : Colors.white70,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final playerTurn = !_locked && !_over;
    return GameScaffold(
      title: 'X - O',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 24),
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.black.withOpacity(0.25),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: kGoldLight.withOpacity(0.4)),
            ),
            child: Row(
              children: [
                _levelBtn('سهل', !_hard, () {
                  setState(() => _hard = false);
                  _reset(first: true);
                }),
                const SizedBox(width: 4),
                _levelBtn('صعب', _hard, () {
                  setState(() => _hard = true);
                  _reset(first: true);
                }),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              _player('أنت', 'X', _wins, playerTurn, kGoldLight),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Column(
                  children: [
                    const Text('تعادل', style: TextStyle(color: Colors.white60, fontSize: 11)),
                    Text(
                      '$_draws',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
              ),
              _player('الحاسوب', 'O', _losses, !playerTurn && !_over, kTurquoise),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _msg,
                key: ValueKey(_msg),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: _board(),
            ),
          ),
          const SizedBox(height: 22),
          goldButton('جولة جديدة', () => _reset(), icon: Icons.replay),
const SizedBox(height: 12),
              GameBannerAd(
                adUnitId: kAdsTestMode ? kAdBannerTestId : kAdBannerRealId,
              ),
        ],
      ),
    );
  }
}

// ---------------------- فرز المياه الملونة ----------------------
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
  Color(0xFF90A4AE),
];

class _TubePainter extends CustomPainter {
  final List<int> layers;
  final bool selected;
  final double wave;
  final int cap;
  _TubePainter(this.layers, this.selected, this.wave, this.cap);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final body = Path()
      ..addRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(w * 0.08, h * 0.06, w * 0.84, h * 0.92),
          topLeft: Radius.circular(w * 0.12),
          topRight: Radius.circular(w * 0.12),
          bottomLeft: Radius.circular(w * 0.42),
          bottomRight: Radius.circular(w * 0.42),
        ),
      );
    // ظل / توهج
    canvas.drawPath(
      body.shift(const Offset(0, 6)),
      Paint()
        ..color = Colors.black.withOpacity(0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
    );
    if (selected) {
      canvas.drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 8
          ..color = kTurquoise.withOpacity(0.7)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      );
    }
    // زجاج
    canvas.drawPath(body, Paint()..color = Colors.white.withOpacity(0.10));

    // السائل
    canvas.save();
    canvas.clipPath(body);
    final top = h * 0.14;
    final bottom = h * 0.98;
    final layerH = (bottom - top) / cap;
    for (int i = 0; i < layers.length; i++) {
      final col = _kWaterColors[layers[i]];
      final y1 = bottom - (i + 1) * layerH;
      final y0 = bottom - i * layerH;
      final rect = Rect.fromLTRB(0, y1, w, y0 + 1);
      canvas.drawRect(
        rect,
        Paint()
          ..shader = LinearGradient(
            colors: [
              shadeColor(col, -0.16),
              col,
              shadeColor(col, 0.16),
              shadeColor(col, -0.1),
            ],
            stops: const [0.0, 0.35, 0.62, 1.0],
          ).createShader(rect),
      );
    }
    if (layers.isNotEmpty) {
      final y = bottom - layers.length * layerH;
      final col = _kWaterColors[layers.last];
      final bob = sin(wave * 2 * pi) * 1.3;
      canvas.drawOval(
        Rect.fromLTWH(w * 0.08, y - 4 + bob, w * 0.84, 8),
        Paint()..color = shadeColor(col, 0.22),
      );
    }
    // فقاعات صغيرة
    if (layers.isNotEmpty) {
      final y = bottom - layers.length * layerH;
      final bp = Paint()..color = Colors.white.withOpacity(0.35);
      canvas.drawCircle(Offset(w * 0.62, y + layerH * 0.5 + sin(wave * 2 * pi) * 3), 2.2, bp);
      canvas.drawCircle(Offset(w * 0.45, y + layerH * 0.9 + cos(wave * 2 * pi) * 3), 1.6, bp);
    }
    canvas.restore();

    // حافة الزجاج
    canvas.drawPath(
      body,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = selected ? 3.2 : 2
        ..color = selected ? kTurquoise : Colors.white.withOpacity(0.7),
    );
    // لمعة
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.17, h * 0.16, w * 0.07, h * 0.56),
        Radius.circular(w * 0.035),
      ),
      Paint()..color = Colors.white.withOpacity(0.38),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.17, h * 0.76, w * 0.07, h * 0.06),
        Radius.circular(w * 0.035),
      ),
      Paint()..color = Colors.white.withOpacity(0.3),
    );
    // فوهة الانبوب
    canvas.drawOval(
      Rect.fromLTWH(w * 0.04, h * 0.035, w * 0.92, h * 0.065),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..color = Colors.white.withOpacity(0.8),
    );
  }

  @override
  bool shouldRepaint(covariant _TubePainter old) => true;
}

class WaterSortScreen extends StatefulWidget {
  const WaterSortScreen({super.key});

  @override
  State<WaterSortScreen> createState() => _WaterSortScreenState();
}

class _WaterSortScreenState extends State<WaterSortScreen>
    with SingleTickerProviderStateMixin {
  static const int _cap = 4;
  late final AnimationController _wave;
  int _level = 1;
  List<List<int>> _tubes = [];
  final List<List<List<int>>> _history = [];
  int _sel = -1;
  int _moves = 0;
  bool _won = false;
  bool _extraUsed = false;

  @override
  void initState() {
    super.initState();
    _wave = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat();
    _boot();
  }

  @override
  void dispose() {
    _wave.dispose();
    super.dispose();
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
    if (!mounted) return;
    setState(() {
      _tubes = t;
      _history.clear();
      _sel = -1;
      _moves = 0;
      _won = false;
      _extraUsed = false;
    });
  }

  bool _solved() => _tubes.every(
        (t) => t.isEmpty || (t.length == _cap && t.every((v) => v == t[0])),
      );

  List<List<int>> _copy() => _tubes.map((t) => [...t]).toList();

  void _tap(int i) {
    if (_won) return;
    if (_sel == -1) {
      if (_tubes[i].isNotEmpty) {
        Sfx.play(SfxKind.select);
        setState(() => _sel = i);
      }
      return;
    }
    if (_sel == i) {
      Sfx.play(SfxKind.undo);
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
    final filled = dst.length == _cap && dst.every((v) => v == dst[0]);
    setState(() {
      _sel = -1;
      _moves++;
      _won = _solved();
    });
    Sfx.play(SfxKind.pour);
    if (_won) {
      GameStore.setInt('water_level', _level + 1);
      Future.delayed(const Duration(milliseconds: 420), () {
        Sfx.play(SfxKind.win);
      });
    } else if (filled) {
      Future.delayed(const Duration(milliseconds: 320), () {
        Sfx.play(SfxKind.full);
      });
    }
  }

  void _nextLevel() {
    _level++;
    _build();
  }

  void _undo() {
    if (_history.isEmpty || _won) return;
    Sfx.play(SfxKind.undo);
    setState(() {
      _tubes = _history.removeLast();
      _sel = -1;
      if (_moves > 0) _moves--;
    });
  }

  void _addTube() {
    if (_extraUsed || _won) return;
    Sfx.play(SfxKind.pop);
    setState(() {
      _tubes.add([]);
      _extraUsed = true;
    });
  }

  Widget _tube(int i) {
    final selected = _sel == i;
    return GestureDetector(
      onTap: () => _tap(i),
      child: AnimatedSlide(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        offset: selected ? const Offset(0, -0.12) : Offset.zero,
        child: SizedBox(
          width: 60,
          height: 180,
          child: CustomPaint(
            painter: _TubePainter(_tubes[i], selected, _wave.value, _cap),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final done = _tubes
        .where((t) => t.length == _cap && t.every((v) => v == t[0]))
        .length;
    final colors = min(3 + (_level - 1) ~/ 2, _kWaterColors.length);
    return GameScaffold(
      title: 'فرز المياه',
      child: Stack(
        children: [
          ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  statPill('المرحلة $_level', icon: Icons.flag_rounded),
                  statPill('$done / $colors', color: kTurquoise, icon: Icons.check_circle),
                  statPill('$_moves حركة', icon: Icons.swap_vert),
                ],
              ),
              const SizedBox(height: 8),
              const Center(
                child: Text(
                  'اضغط أنبوب ثم الأنبوب اللي تريد تصب بيه',
                  style: TextStyle(color: Colors.white60, fontSize: 13),
                ),
              ),
              const SizedBox(height: 16),
              GlassCard(
                padding: const EdgeInsets.fromLTRB(8, 24, 8, 14),
                radius: 26,
                child: AnimatedBuilder(
                  animation: _wave,
                  builder: (_, __) => Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 14,
                    runSpacing: 22,
                    children: [for (int i = 0; i < _tubes.length; i++) _tube(i)],
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: _tool(Icons.undo, 'تراجع', _undo)),
                  const SizedBox(width: 10),
                  Expanded(child: _tool(Icons.refresh, 'إعادة', _build)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _tool(
                      Icons.add_circle_outline,
                      'أنبوب إضافي',
                      _extraUsed ? null : _addTube,
                    ),
                  ),
                ],
              ),
            ],
          ),
          if (_won) ...[
            Positioned.fill(
              child: Container(color: Colors.black.withOpacity(0.55)),
            ),
            const Positioned.fill(child: ConfettiBurst()),
            Center(
              child: Padding(
                padding: const EdgeInsets.all(26),
                child: GlassCard(
                  padding: const EdgeInsets.all(22),
                  radius: 26,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('🎉', style: TextStyle(fontSize: 56)),
                      const SizedBox(height: 6),
                      const Text(
                        'أحسنت!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'خلصت المرحلة $_level بـ $_moves حركة',
                        style: const TextStyle(color: Colors.white70, fontSize: 15),
                      ),
                      const SizedBox(height: 18),
                      goldButton('المرحلة التالية', _nextLevel, icon: Icons.arrow_back_rounded),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _tool(IconData icon, String label, VoidCallback? tap) {
    return Opacity(
      opacity: tap == null ? 0.4 : 1,
      child: GestureDetector(
        onTap: tap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white.withOpacity(0.08),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kGoldLight.withOpacity(0.6)),
          ),
          child: Column(
            children: [
              Icon(icon, color: kGoldLight, size: 24),
              const SizedBox(height: 3),
              Text(label, style: const TextStyle(color: Colors.white, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------- محيبس ----------------------
void paintGoldRing(Canvas canvas, Offset c, double r) {
  canvas.drawCircle(
    c,
    r * 1.35,
    Paint()
      ..color = kGold.withOpacity(0.4)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
  );
  final rect = Rect.fromCircle(center: c, radius: r);
  canvas.drawCircle(
    c,
    r,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * 0.42
      ..shader = const SweepGradient(
        colors: [kGoldLight, kGold, kGoldDeep, kGoldLight],
      ).createShader(rect),
  );
  final gem = Path()
    ..moveTo(c.dx, c.dy - r * 1.6)
    ..lineTo(c.dx + r * 0.45, c.dy - r * 1.12)
    ..lineTo(c.dx, c.dy - r * 0.7)
    ..lineTo(c.dx - r * 0.45, c.dy - r * 1.12)
    ..close();
  canvas.drawPath(
    gem,
    Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFFD6FBFF), Color(0xFF29B6F6)],
      ).createShader(gem.getBounds()),
  );
  canvas.drawPath(
    gem,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = Colors.white,
  );
}

class RingIconPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    paintGoldRing(canvas, Offset(s.width / 2, s.height * 0.62), s.width * 0.26);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// فانوس رمضاني للزينة
class LanternPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width;
    final h = s.height;
    final cx = w / 2;
    canvas.drawCircle(
      Offset(cx, h * 0.58),
      w * 0.95,
      Paint()
        ..color = const Color(0x55FFB300)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    final gold = Paint()
      ..shader = const LinearGradient(
        colors: [kGoldDeep, kGoldLight, kGoldDeep],
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawLine(
      Offset(cx, 0),
      Offset(cx, h * 0.12),
      Paint()
        ..color = kGoldDeep
        ..strokeWidth = 2,
    );
    final cap = Path()
      ..moveTo(cx, h * 0.12)
      ..lineTo(cx + w * 0.34, h * 0.28)
      ..lineTo(cx - w * 0.34, h * 0.28)
      ..close();
    canvas.drawPath(cap, gold);
    final body = RRect.fromRectAndRadius(
      Rect.fromLTWH(cx - w * 0.3, h * 0.28, w * 0.6, h * 0.46),
      Radius.circular(w * 0.14),
    );
    canvas.drawRRect(
      body,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0xFFFFF3B0), Color(0xFFFFB300), Color(0xFFB36B00)],
        ).createShader(body.outerRect),
    );
    final rib = Paint()
      ..color = kGoldDeep.withOpacity(0.8)
      ..strokeWidth = 1.6;
    canvas.drawLine(Offset(cx, h * 0.28), Offset(cx, h * 0.74), rib);
    canvas.drawLine(Offset(cx - w * 0.15, h * 0.28), Offset(cx - w * 0.15, h * 0.74), rib);
    canvas.drawLine(Offset(cx + w * 0.15, h * 0.28), Offset(cx + w * 0.15, h * 0.74), rib);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(cx - w * 0.36, h * 0.72, w * 0.72, h * 0.07),
        const Radius.circular(4),
      ),
      gold,
    );
    final foot = Path()
      ..moveTo(cx - w * 0.28, h * 0.79)
      ..lineTo(cx + w * 0.28, h * 0.79)
      ..lineTo(cx, h * 0.95)
      ..close();
    canvas.drawPath(foot, gold);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

// طاولة خشبية تُرى من الاعلى
class WoodTablePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size s) {
    final rnd = Random(7);
    const plank = 70.0;
    for (double x = 0; x < s.width; x += plank) {
      final t = rnd.nextDouble();
      final base = Color.lerp(const Color(0xFF6E4624), const Color(0xFF4F3119), t)!;
      final r = Rect.fromLTWH(x, 0, plank, s.height);
      canvas.drawRect(
        r,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
            colors: [
              Color.lerp(base, Colors.black, 0.18)!,
              base,
              Color.lerp(base, Colors.black, 0.12)!,
            ],
          ).createShader(r),
      );
      final grain = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.black.withOpacity(0.10);
      for (int k = 0; k < 5; k++) {
        final gx = x + 8 + rnd.nextDouble() * (plank - 16);
        final path = Path()..moveTo(gx, 0);
        for (double y = 0; y < s.height; y += 90) {
          path.quadraticBezierTo(
            gx + (rnd.nextDouble() - 0.5) * 10,
            y + 45,
            gx,
            y + 90,
          );
        }
        canvas.drawPath(path, grain);
      }
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, s.height),
        Paint()
          ..color = Colors.black.withOpacity(0.45)
          ..strokeWidth = 1.6,
      );
    }
    final rect = Offset.zero & s;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(0, -0.2),
          radius: 1.0,
          colors: [Color(0x00000000), Color(0x99000000)],
        ).createShader(rect),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _MehibesLantern extends StatelessWidget {
  const _MehibesLantern();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: SizedBox(
          width: 38,
          height: 62,
          child: CustomPaint(painter: LanternPainter()),
        ),
      );
}

class MehibesScreen extends StatefulWidget {
  const MehibesScreen({super.key});

  @override
  State<MehibesScreen> createState() => _MehibesScreenState();
}

class _MehibesScreenState extends State<MehibesScreen>
    with SingleTickerProviderStateMixin {
  static const int _fists = 6;
  static const int _rounds = 6;

  late final AnimationController _shake;
  Timer? _mixTimer;
  int _gen = 0; // لالغاء حركة الحاسوب عند الخروج او اعادة اللعب
  int _round = 1; // الفردية: انت تدوّر، الزوجية: انت تخبّي
  int _score = 0;
  int _ring = -1;
  int _sel = -1; // القبضة التي اخترتها للبحث
  int _cmp = -1; // القبضة التي يتعامل معها الحاسوب الان
  List<bool> _out = List.filled(_fists, false); // القبضات المستبعدة (مفتوحة)
  String _msg = '';
  bool _revealed = false;
  bool _done = false;
  bool _mixing = false;
  bool _compBusy = false;
  final List<int> _myHides = [];

  bool get _youGuess => _round.isOdd;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _prepare();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final n in ['fist_a', 'fist_b', 'hand_open', 'hand_ring']) {
      precacheImage(AssetImage('assets/$n.png'), context);
    }
  }

  @override
  void dispose() {
    _gen++;
    _mixTimer?.cancel();
    _shake.dispose();
    super.dispose();
  }

  void _prepare() {
    _gen++;
    _out = List.filled(_fists, false);
    _ring = _youGuess ? _gRng.nextInt(_fists) : -1;
    _sel = -1;
    _cmp = -1;
    _msg = '';
    _revealed = false;
    _compBusy = false;
    _mixTimer?.cancel();
    _mixing = _youGuess;
    if (_mixing) {
      if (!_shake.isAnimating) _shake.repeat();
      _mixTimer = Timer(const Duration(milliseconds: 1300), () {
        if (mounted) {
          _shake.stop();
          setState(() => _mixing = false);
        }
      });
    } else {
      _shake.stop();
    }
  }

  void _finish(bool youWin, {required String msg}) {
    Sfx.play(youWin ? SfxKind.good : SfxKind.bad);
    setState(() {
      _revealed = true;
      _compBusy = false;
      _cmp = -1;
      _msg = msg;
      if (youWin) _score++;
    });
  }

  void _tap(int i) {
    if (_revealed || _mixing || _compBusy) return;
    if (_youGuess) {
      if (_out[i]) return;
      Sfx.play(SfxKind.tap);
      setState(() {
        _sel = _sel == i ? -1 : i;
        _msg = '';
      });
    } else {
      if (_ring != -1) return;
      Sfx.play(SfxKind.tap);
      setState(() {
        _ring = i;
        _myHides.add(i);
      });
      _computerSearch();
    }
  }

  // بات: تستبعد القبضة لانك تظنها فاضية
  void _bat() {
    if (_revealed || _mixing || _sel < 0) return;
    final f = _sel;
    if (f == _ring) {
      _finish(false, msg: 'قلت بات وكان بيها الخاتم! نقطة للحاسوب');
      return;
    }
    setState(() {
      _out[f] = true;
      _sel = -1;
    });
    final alive = _out.where((o) => !o).length;
    if (alive == 1) {
      final last = _out.indexOf(false);
      _finish(true, msg: '🎉 ما بقت غيرها... الخاتم بالقبضة ${last + 1}! نقطة إلك');
      return;
    }
    Sfx.play(SfxKind.click);
    setState(() => _msg = 'فاضية! بقت $alive قبضات');
  }

  // ضرب: تحدد ان الخاتم بهذي القبضة
  void _strike() {
    if (_revealed || _mixing || _sel < 0) return;
    if (_sel == _ring) {
      _finish(true, msg: '🎉 ضربت وصادت! نقطة إلك');
    } else {
      _finish(false, msg: 'ضربت غلط... الخاتم كان بالقبضة ${_ring + 1}');
    }
  }

  // الحاسوب يدوّر على الخاتم الذي خبّيته: بات على قبضات ثم ضرب
  Future<void> _computerSearch() async {
    final gen = ++_gen;
    setState(() => _compBusy = true);
    final order = List<int>.generate(_fists, (i) => i)..shuffle(_gRng);
    if (_myHides.length > 1 && _gRng.nextInt(100) < 45) {
      final counts = List.filled(_fists, 0);
      for (final h in _myHides.sublist(0, _myHides.length - 1)) {
        counts[h]++;
      }
      int best = 0;
      for (int i = 1; i < _fists; i++) {
        if (counts[i] > counts[best]) best = i;
      }
      order.remove(best);
      order.insert(0, best);
    }
    final strikeAt = _gRng.nextInt(_fists);
    for (int idx = 0; idx <= strikeAt; idx++) {
      await Future.delayed(const Duration(milliseconds: 900));
      if (!mounted || gen != _gen) return;
      final f = order[idx];
      final strike = idx == strikeAt;
      setState(() {
        _cmp = f;
        _msg = strike
            ? 'الحاسوب: ضرب على القبضة ${f + 1}!'
            : 'الحاسوب: بات على القبضة ${f + 1}';
      });
      await Future.delayed(const Duration(milliseconds: 650));
      if (!mounted || gen != _gen) return;
      if (strike) {
        if (f == _ring) {
          _finish(false, msg: 'الحاسوب لگى الخاتم، نقطة إله');
        } else {
          _finish(true, msg: '😎 الحاسوب ضرب غلط! نقطة إلك');
        }
        return;
      }
      if (f == _ring) {
        _finish(true, msg: '😎 الحاسوب استبعد قبضة الخاتم! نقطة إلك');
        return;
      }
      Sfx.play(SfxKind.click);
      setState(() {
        _out[f] = true;
        _cmp = -1;
      });
    }
  }

  void _next() {
    if (_round >= _rounds) {
      Sfx.play(_score > _rounds / 2
          ? SfxKind.win
          : (_score * 2 == _rounds ? SfxKind.draw : SfxKind.lose));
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
    if (_mixing) return 'الحاسوب يخبّي الخاتم...';
    if (_msg.isNotEmpty) return _msg;
    if (_youGuess) {
      return _sel < 0
          ? 'دوّر على الخاتم: اضغط قبضة ثم انطي «بات» أو «ضرب»'
          : 'القبضة ${_sel + 1}: بات لو ضرب؟';
    }
    return 'دورك تخبّي: اضغط القبضة اللي تخبّي بيها الخاتم';
  }

  Widget _fist(int i) {
    final isRing = _revealed && i == _ring;
    final String img;
    if (isRing) {
      img = 'assets/hand_ring.png';
    } else if (_out[i]) {
      img = 'assets/hand_open.png';
    } else {
      img = i.isEven ? 'assets/fist_a.png' : 'assets/fist_b.png';
    }
    Color? glow;
    if (isRing) {
      glow = kTurquoise;
    } else if (_revealed && i == _sel) {
      glow = const Color(0xFFFF5252);
    } else if (_cmp == i) {
      glow = const Color(0xFFFFB300);
    } else if (_sel == i && !_revealed) {
      glow = kGold;
    }
    // هالة خفيفة تحت اليد: حمراء = ايدي الحاسوب، زرقاء = ايديك
    final side = _youGuess ? const Color(0xFFB02A3C) : const Color(0xFF2A7DE1);
    final aura = glow ?? side;
    final selected = _sel == i && !_revealed;
    final faded = _out[i] && !isRing;
    final showBadge = !_youGuess && !_revealed && i == _ring;
    return GestureDetector(
      onTap: () => _tap(i),
      child: AnimatedBuilder(
        animation: _shake,
        builder: (_, child) {
          final a = _mixing ? sin((_shake.value + i * 0.25) * 2 * pi) * 0.12 : 0.0;
          return Transform.rotate(angle: a, child: child);
        },
        child: AnimatedScale(
          scale: selected ? 1.1 : 1.0,
          duration: const Duration(milliseconds: 180),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 118,
                width: double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 104,
                      height: 104,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            aura.withOpacity(glow != null ? 0.65 : 0.32),
                            aura.withOpacity(0),
                          ],
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Opacity(
                        opacity: faded ? 0.5 : 1.0,
                        child: Image.asset(
                          img,
                          fit: BoxFit.contain,
                          gaplessPlayback: true,
                          filterQuality: FilterQuality.medium,
                        ),
                      ),
                    ),
                    if (showBadge)
                      Positioned(
                        bottom: 0,
                        right: 4,
                        child: SizedBox(
                          width: 30,
                          height: 30,
                          child: CustomPaint(painter: RingIconPainter()),
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                '${i + 1}',
                style: const TextStyle(
                  color: kGoldLight,
                  fontWeight: FontWeight.bold,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // قماش اخضر بحافة ذهبية تُوضع عليه القبضات
  Widget _mat(Widget child) {
    return Container(
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF14664F), Color(0xFF0A3B2E)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: kGoldLight, width: 2.4),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.5),
            blurRadius: 18,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Stack(
          children: [
            const GeoPattern(color: Color(0x22F3D98B), cell: 36),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
              child: child,
            ),
          ],
        ),
      ),
    );
  }

  Widget _actBtn(String label, IconData icon, Color c, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [c, Color.lerp(c, Colors.black, 0.3)!],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kGoldLight, width: 1.6),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _controls() {
    if (_revealed) {
      return goldButton(
        _round >= _rounds ? 'النتيجة' : 'الجولة التالية',
        _next,
        icon: Icons.arrow_back_rounded,
      );
    }
    if (_youGuess && !_mixing && _sel >= 0) {
      return Row(
        children: [
          _actBtn('بات', Icons.block_rounded, const Color(0xFF2A7DE1), _bat),
          const SizedBox(width: 12),
          _actBtn('ضرب', Icons.gavel_rounded, const Color(0xFFC9890F), _strike),
        ],
      );
    }
    return const SizedBox(height: 52);
  }

  @override
  Widget build(BuildContext context) {
    Widget content;
    if (_done) {
      final won = _score > _rounds / 2;
      final draw = _score * 2 == _rounds;
      content = Stack(
        children: [
          ListView(
            padding: const EdgeInsets.all(22),
            children: [
              const SizedBox(height: 20),
              Center(child: glowCircle(won ? '🏆' : (draw ? '🤝' : '💪'), size: 110)),
              const SizedBox(height: 16),
              Center(
                child: Text(
                  won ? 'فزت بالمحيبس!' : (draw ? 'تعادل' : 'الحاسوب فاز هالمرة'),
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              GlassCard(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _scoreCol('نقاطك', '$_score', kGoldLight),
                    Container(width: 1, height: 40, color: Colors.white24),
                    _scoreCol('الحاسوب', '${_rounds - _score}', kTurquoise),
                  ],
                ),
              ),
              const SizedBox(height: 26),
              goldButton('العب مرة ثانية', _restart, icon: Icons.replay),
            ],
          ),
          if (won) const Positioned.fill(child: ConfettiBurst()),
        ],
      );
    } else {
      content = ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              statPill('الجولة $_round / $_rounds', icon: Icons.flag_rounded),
              statPill(
                _youGuess ? 'أنت تدوّر' : 'أنت تخبّي',
                color: kTurquoise,
                icon: _youGuess ? Icons.search : Icons.visibility_off,
              ),
              statPill('$_score', icon: Icons.star_rounded),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 70,
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Positioned(left: 0, top: 0, child: _MehibesLantern()),
                const Positioned(right: 0, top: 0, child: _MehibesLantern()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 50),
                  child: Center(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: Text(
                        _info,
                        key: ValueKey(_info),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _mat(
            Column(
              children: [
                for (int row = 0; row < 2; row++)
                  Padding(
                    padding: EdgeInsets.only(bottom: row == 0 ? 6 : 0),
                    child: Row(
                      children: [
                        for (int j = 0; j < 3; j++)
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 5),
                              child: _fist(row * 3 + j),
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          _controls(),
        ],
      );
    }
    return Scaffold(
      backgroundColor: const Color(0xFF3A2312),
      appBar: iqAppBar(
        title: const Text('محيبس', style: TextStyle(fontWeight: FontWeight.bold)),
      ),
      body: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                    child: CustomPaint(painter: WoodTablePainter())),
                SafeArea(child: content),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: GameBannerAd(
              adUnitId: kAdsTestMode ? kAdBannerTestId : kAdBannerRealId,
            ),
          ),
        ],
      ),
    );
  }

  Widget _scoreCol(String label, String value, Color c) => Column(
        children: [
          Text(
            value,
            style: TextStyle(color: c, fontSize: 30, fontWeight: FontWeight.bold),
          ),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ],
      );
}

// ---- محيبس بين لاعبين: الخاتم مخفي على الخادم ولا يراه الخصم ----
class MehibesVsScreen extends StatefulWidget {
  final Map challenge;
  final bool iAmChallenger;
  final String oppNumber;
  final String oppName;
  const MehibesVsScreen({
    super.key,
    required this.challenge,
    required this.iAmChallenger,
    required this.oppNumber,
    required this.oppName,
  });

  @override
  State<MehibesVsScreen> createState() => _MehibesVsScreenState();
}

class _MehibesVsScreenState extends State<MehibesVsScreen>
    with SingleTickerProviderStateMixin {
  static const int _fists = 6;
  static const int _rounds = 6;

  late final AnimationController _shake;
  Timer? _pollTimer;
  late final String _id = '${widget.challenge['id']}';
  int _round = 1;
  String _phase = 'hide'; // hide | search | finished
  List<bool> _out = List.filled(_fists, false);
  Map<String, int> _scores = {};
  int? _reveal;
  String _msg = '';
  String _winner = '';
  int _sel = -1;
  bool _busy = false;
  bool _sending = false;
  final String _me = LocalStore.personalNumber;
  bool _finished = false;

  bool get _over => _phase == 'finished' || _finished;

  // الفردي: الزوجية الخصم يدوّر، الفردية انت تدوّر
  bool get _iSearch {
    final searcherIsChallenger = _round.isOdd;
    return searcherIsChallenger == widget.iAmChallenger;
  }

  int get _myScore => _scores[_me] ?? 0;
  int get _oppScore => _scores[widget.oppNumber] ?? 0;

  @override
  void initState() {
    super.initState();
    _shake = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _apply(widget.challenge, first: true);
    _pollTimer = Timer.periodic(
        const Duration(milliseconds: 1500), (_) => _pollNow());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    for (final n in ['fist_a', 'fist_b', 'hand_open', 'hand_ring']) {
      precacheImage(AssetImage('assets/$n.png'), context);
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _shake.dispose();
    super.dispose();
  }

  void _apply(Map c, {bool first = false}) {
    if (_sending) return;
    final status = '${c['status'] ?? ''}';
    final gdRaw = c['game_data'];
    final gd =
        gdRaw is Map ? Map<String, dynamic>.from(gdRaw) : <String, dynamic>{};
    if (gd.isEmpty && !first && status != 'finished') return;
    final round = int.tryParse('${gd['round']}') ?? 1;
    final phase = gd.isEmpty ? 'hide' : '${gd['phase'] ?? 'hide'}';
    var out = List.filled(_fists, false);
    if (gd['out'] is List) {
      final l = gd['out'] as List;
      for (int i = 0; i < l.length && i < _fists; i++) {
        out[i] = '${l[i]}' == 'true';
      }
    }
    final scores = <String, int>{};
    if (gd['scores'] is Map) {
      (gd['scores'] as Map).forEach((k, v) {
        scores['$k'] = int.tryParse('$v') ?? 0;
      });
    }
    final wasOver = _over;
    final wasRound = _round;
    if (!mounted) return;
    setState(() {
      _round = round;
      _phase = phase;
      _finished = status == 'finished' || phase == 'finished';
      _out = out;
      _scores = scores;
      _reveal = gd['reveal'] == null ? null : int.tryParse('${gd['reveal']}');
      _msg = '${gd['msg'] ?? ''}';
      _winner = '${c['winner_number'] ?? ''}';
      if (_phase != 'search') _sel = -1;
    });
    if (_over || _phase != 'hide' || _iSearch) {
      _shake.stop();
    } else if (!_shake.isAnimating) {
      _shake.repeat();
    }
    if (!first) {
      if (!wasOver && _over) {
        Sfx.play(_winner == _me
            ? SfxKind.win
            : (_winner == 'draw' ? SfxKind.draw : SfxKind.lose));
      } else if (_round != wasRound) {
        Sfx.play(SfxKind.round);
      }
    }
    if (_over) _pollTimer?.cancel();
  }

  Future<void> _pollNow() async {
    if (_busy || _sending || _over) return;
    _busy = true;
    try {
      final c = await Challenges.get(_id);
      if (c != null && mounted) _apply(c);
    } catch (_) {}
    _busy = false;
  }

  void _say(String t) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));
  }

  Future<void> _hide(int i) async {
    if (_sending || _over || _phase != 'hide' || _iSearch || _out[i]) return;
    setState(() => _sending = true);
    try {
      final r = await ApiClient.rpc('iq_mehibes_hide', {
        'p_token': LocalStore.token,
        'p_challenge': int.tryParse(_id) ?? widget.challenge['id'],
        'p_ring': i,
      });
      _sending = false;
      if (r is Map && r['error'] == null) {
        Sfx.play(SfxKind.tap);
        await _pollNow();
      } else {
        _say('تعذر تنفيذ الحركة، حاول مرة ثانية');
      }
    } catch (_) {
      _sending = false;
      _say('تعذر الاتصال، حاول مرة ثانية');
    }
  }

  Future<void> _act(String action) async {
    if (_sending || _over || _phase != 'search' || !_iSearch || _sel < 0) return;
    final f = _sel;
    setState(() => _sending = true);
    try {
      final r = await ApiClient.rpc('iq_mehibes_action', {
        'p_token': LocalStore.token,
        'p_challenge': int.tryParse(_id) ?? widget.challenge['id'],
        'p_action': action,
        'p_fist': f,
      });
      _sending = false;
      if (r is Map && r['error'] == null) {
        Sfx.play(action == 'strike' ? SfxKind.click : SfxKind.pop);
        await _pollNow();
      } else {
        _say('تعذر تنفيذ الحركة، حاول مرة ثانية');
      }
    } catch (_) {
      _sending = false;
      _say('تعذر الاتصال، حاول مرة ثانية');
    }
  }

  Future<void> _confirmLeave() async {
    if (_over) {
      if (mounted) Navigator.pop(context);
      return;
    }
    try {
      final cur = await Challenges.get(_id);
      if (cur != null && '${cur['status']}' == 'finished') {
        if (mounted) Navigator.pop(context);
        return;
      }
    } catch (_) {}
    final leave = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('الانسحاب من اللعبة؟'),
        content: const Text('اذا انسحبت سيفوز صديقك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('كمّل'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('انسحب'),
          ),
        ],
      ),
    );
    if (leave == true) {
      try {
        await ApiClient.rpc('iq_game_forfeit', {
          'p_token': LocalStore.token,
          'p_challenge': int.tryParse(_id) ?? widget.challenge['id'],
        });
      } catch (_) {
        try {
          await Challenges.patch(widget.challenge['id'], {
            'status': 'finished',
            'winner_number': widget.oppNumber,
            'finished_at': DateTime.now().toUtc().toIso8601String(),
          });
        } catch (_) {}
      }
      if (mounted) Navigator.pop(context);
    }
  }

  String get _info {
    if (_over) {
      if (_winner == _me) return 'فزت بالمحيبس!';
      if (_winner == 'draw') return 'تعادل';
      return '${widget.oppName} فاز هالمره';
    }
    if (_reveal != null && _msg.isNotEmpty) {
      switch (_msg) {
        case 'bat_hit':
          return 'بات على الخاتم! نقطة للخبّي';
        case 'bat_win':
          return 'بقيت قبضة واحدة فيها الخاتم! نقطة للدوّّر';
        case 'strike_win':
          return 'ضربة صائبة! نقطة للدوّّر';
        case 'strike_miss':
          return 'ضربة خاطئة! نقطة للخبّي';
      }
    }
    if (_phase == 'hide') {
      if (!_iSearch) return 'اختر القبضة اللي تخبّي بها الخاتم';
      return '${widget.oppName} يخبّي الخاتم...';
    }
    if (!_iSearch) return 'الخصم يدوّر على الخاتم...';
    return _sel < 0
        ? 'دوّر على الخاتم: اضغط قبضة ثم بات أو ضرب'
        : 'القبضة ${_sel + 1}: بات لو ضرب؟';
  }

  Widget _fist(int i) {
    final isReveal = _reveal != null && i == _reveal;
    final String img;
    if (isReveal) {
      img = 'assets/hand_ring.png';
    } else if (_out[i]) {
      img = 'assets/hand_open.png';
    } else {
      img = i.isEven ? 'assets/fist_a.png' : 'assets/fist_b.png';
    }
    Color? glow;
    if (isReveal) {
      glow = kTurquoise;
    } else if (_sel == i && !_over && _phase == 'search' && _iSearch) {
      glow = kGold;
    }
    final faded = _out[i] && !isReveal;
    final tappable = !_over &&
        !_sending &&
        _reveal == null &&
        !_out[i] &&
        ((_phase == 'hide' && !_iSearch) || (_phase == 'search' && _iSearch));
    return GestureDetector(
      onTap: tappable
          ? () {
              if (_phase == 'hide') {
                _hide(i);
              } else {
                Sfx.play(SfxKind.select);
                setState(() => _sel = _sel == i ? -1 : i);
              }
            }
          : null,
      child: AnimatedScale(
        scale: _sel == i ? 1.08 : 1.0,
        duration: const Duration(milliseconds: 160),
        child: Opacity(
          opacity: faded ? 0.45 : 1.0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: 110,
                width: double.infinity,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    if (glow != null)
                      Container(
                        width: 96,
                        height: 96,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(
                            colors: [
                              glow.withOpacity(0.55),
                              glow.withOpacity(0),
                            ],
                          ),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: Image.asset(
                        img,
                        fit: BoxFit.contain,
                        gaplessPlayback: true,
                        filterQuality: FilterQuality.medium,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                '${i + 1}',
                style: const TextStyle(
                  color: kGoldLight,
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actBtn(String label, IconData icon, Color c, VoidCallback onTap) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [c, Color.lerp(c, Colors.black, 0.3)!],
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: kGoldLight, width: 1.6),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, color: Colors.white, size: 20),
              const SizedBox(width: 8),
              Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_over) {
      final win = _winner == _me;
      final draw = _winner == 'draw';
      body = Stack(
        children: [
          Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  glowCircle(win ? '🏆' : (draw ? '🤝' : '💪'), size: 100),
                  const SizedBox(height: 16),
                  Text(
                    _info,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 14),
                  GlassCard(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        Column(
                          children: [
                            Text(
                              '$_myScore',
                              style: TextStyle(
                                color: kGoldLight,
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Text(
                              'نقاطك',
                              style: TextStyle(color: Colors.white70, fontSize: 12),
                            ),
                          ],
                        ),
                        Container(width: 1, height: 40, color: Colors.white24),
                        Column(
                          children: [
                            Text(
                              '$_oppScore',
                              style: TextStyle(
                                color: kTurquoise,
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              widget.oppName,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 26),
                  goldButton(
                    'رجوع',
                    () => Navigator.pop(context),
                    icon: Icons.arrow_back,
                  ),
                ],
              ),
            ),
          ),
          if (win) const Positioned.fill(child: IgnorePointer(child: ConfettiBurst())),
        ],
      );
    } else {
      final canAct = _phase == 'search' &&
          _iSearch &&
          _sel >= 0 &&
          !_sending &&
          _reveal == null;
      final mixing = _phase == 'hide' && !_iSearch;
      body = ListView(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              statPill('الجولة $_round / $_rounds', icon: Icons.flag_rounded),
              statPill(
                _phase == 'hide' ? 'تخبئة' : 'بحث',
                color: kTurquoise,
                icon: _phase == 'hide' ? Icons.visibility_off : Icons.search,
              ),
              statPill('$_myScore : $_oppScore', icon: Icons.star_rounded),
            ],
          ),
          const SizedBox(height: 10),
          Center(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 250),
              child: Text(
                _info,
                key: ValueKey(_info),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  shadows: [Shadow(color: Colors.black87, blurRadius: 6)],
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Container(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF14664F), Color(0xFF0A3B2E)],
              ),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: kGoldLight, width: 2.4),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.5),
                  blurRadius: 18,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: AnimatedBuilder(
                animation: _shake,
                builder: (_, child) => Transform.rotate(
                  angle: mixing ? sin(_shake.value * 2 * pi) * 0.05 : 0,
                  child: child,
                ),
                child: Column(
                  children: [
                    for (int row = 0; row < 2; row++)
                      Padding(
                        padding: EdgeInsets.only(bottom: row == 0 ? 6 : 0),
                        child: Row(
                          children: [
                            for (int j = 0; j < 3; j++)
                              Expanded(
                                child: Padding(
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 5),
                                  child: _fist(row * 3 + j),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (canAct)
            Row(
              children: [
                _actBtn('بات', Icons.block_rounded, const Color(0xFF2A7DE1),
                    () => _act('bat')),
                const SizedBox(width: 12),
                _actBtn('ضرب', Icons.gavel_rounded, const Color(0xFFC9890F),
                    () => _act('strike')),
              ],
            )
          else
            const SizedBox(height: 52),
        ],
      );
    }
    return PopScope(
      canPop: _over,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: GameScaffold(
        title: 'محيبس ضد ${widget.oppName}',
        child: body,
      ),
    );
  }
}


// ===================== اللعب مع صديق (تحدي أونلاين) =====================
final Random _mpRng = Random();
const int kInviteSeconds = 120;

String gameTitleOf(String type) => type == 'trivia'
    ? 'بنك المعلومات'
    : (type == 'domino'
        ? 'الدومينو'
        : (type == 'mehibes'
            ? 'محيبس'
            : (type == 'snakes' ? 'السلم والثعبان' : 'X - O')));

// رسالة دعوة اللعب: تصل كإشعار فقط ولا تظهر داخل صفحة المحادثة
bool isGameInviteMsg(Map m) =>
    '${(m['message_type'] ?? 'text')}' == 'text' &&
    '${m['content'] ?? ''}'.startsWith('🎮');

final Set<String> kSeenInvites = <String>{};

Future<void> openInviteFlow(
  BuildContext context, {
  required Map c,
  required String oppNumber,
  required String oppName,
}) async {
  final type = '${c['game_type']}';
  final ok = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (d) => AlertDialog(
      title: const Text('🎮 تحدٍّ جديد'),
      content: Text('$oppName يتحداك بلعبة ${gameTitleOf(type)}'),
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
  if (ok == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final nav = Navigator.of(context);
  try {
    final cur = await Challenges.get(c['id']);
    if (cur == null || '${cur['status']}' != 'pending') {
      messenger.showSnackBar(
        const SnackBar(content: Text('انتهى هذا التحدي')),
      );
      return;
    }
    if (ok) {
      await Challenges.patch(c['id'], {'status': 'accepted'});
      cur['status'] = 'accepted';
      nav.push(
        MaterialPageRoute(
          builder: (_) => buildChallengeGame(
            cur,
            iAmChallenger: false,
            oppNumber: oppNumber,
            oppName: oppName,
          ),
        ),
      );
    } else {
      await Challenges.patch(c['id'], {'status': 'declined'});
    }
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('تعذر الرد على التحدي\n$e'),
        duration: const Duration(seconds: 6),
      ),
    );
  }
}

class Challenges {
  static Future<Map?> create({
    required String to,
    required String type,
    Map<String, dynamic>? data,
  }) async {
    final rows = await ApiClient.insertReturning('game_challenges', {
      'challenger_number': LocalStore.personalNumber,
      'challenged_number': to,
      'game_type': type,
      'status': 'pending',
      'game_data': data ?? <String, dynamic>{},
      'current_turn': LocalStore.personalNumber,
    });
    if (rows.isEmpty) return null;
    return Map.from(rows.first as Map);
  }

  static Future<Map?> get(dynamic id) async {
    final rows = await ApiClient.getRows('game_challenges', {
      'select': '*',
      'id': 'eq.$id',
      'limit': '1',
    });
    if (rows.isEmpty) return null;
    return Map.from(rows.first as Map);
  }

  static Future<void> patch(dynamic id, Map<String, dynamic> body) =>
      ApiClient.updateRows('game_challenges', {'id': 'eq.$id'}, body);

  static Future<List> pendingForMe() {
    final since = DateTime.now()
        .toUtc()
        .add(ApiClient.clockOffset)
        .subtract(const Duration(seconds: kInviteSeconds));
    return ApiClient.getRows('game_challenges', {
      'select': '*',
      'challenged_number': 'eq.${LocalStore.personalNumber}',
      'status': 'eq.pending',
      'created_at': 'gt.${since.toIso8601String()}',
      'order': 'created_at.desc',
    });
  }
}

Future<List<Map<String, dynamic>>> pickTriviaQuestions({int count = 10}) async {
  final rows = await ApiClient.getRows('questions', {
    'select': 'category,question,correct,wrong1,wrong2,wrong3',
    'active': 'eq.true',
    'limit': '2000',
  });
  final pool = <Map<String, dynamic>>[];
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
    pool.add({
      'q': q,
      'c': c,
      'w': w,
      'cat': (m['category'] ?? '').toString().trim(),
    });
  }
  pool.shuffle(_mpRng);
  return pool.take(count).toList();
}

Widget buildChallengeGame(
  Map c, {
  required bool iAmChallenger,
  required String oppNumber,
  required String oppName,
}) {
  if ('${c['game_type']}' == 'trivia') {
    return TriviaVsScreen(
      challenge: c,
      oppNumber: oppNumber,
      oppName: oppName,
    );
  }
  if ('${c['game_type']}' == 'domino') {
    return DominoScreen(
      challenge: c,
      iAmChallenger: iAmChallenger,
      oppNumber: oppNumber,
      oppName: oppName,
    );
  }
  if ('${c['game_type']}' == 'mehibes') {
    return MehibesVsScreen(
      challenge: c,
      iAmChallenger: iAmChallenger,
      oppNumber: oppNumber,
      oppName: oppName,
    );
  }
  if ('${c['game_type']}' == 'snakes') {
    return SnakesScreen(
      challenge: c,
      oppNumber: oppNumber,
      oppName: oppName,
    );
  }
  return XoVsScreen(
    challenge: c,
    iAmChallenger: iAmChallenger,
    oppNumber: oppNumber,
    oppName: oppName,
  );
}

Future<String?> pickGameSheet(BuildContext context) {
  Widget tile(BuildContext c, String emoji, String title, String sub, String v) {
    return GestureDetector(
      onTap: () => Navigator.pop(c, v),
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Colors.white.withOpacity(0.16),
              Colors.white.withOpacity(0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: kGoldLight.withOpacity(0.6)),
        ),
        child: Row(
          children: [
            Text(emoji, style: const TextStyle(fontSize: 34)),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    sub,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left, color: kGoldLight),
          ],
        ),
      ),
    );
  }

  return showModalBottomSheet<String>(
    context: context,
    backgroundColor: kNight,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (c) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 14),
          const Text(
            'اختر اللعبة',
            style: TextStyle(
              color: kGoldLight,
              fontSize: 19,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          tile(c, '❌', 'X - O', 'دور بدور، الاسرع تفكيرا يفوز', 'tictactoe'),
          tile(c, '🧠', 'بنك المعلومات', '10 اسئلة لكلاكما، والاعلى نقاطا يفوز', 'trivia'),
          tile(c, '🎲', 'الدومينو', 'دور بدور، اول من يخلص قطعه يفوز', 'domino'),
          tile(c, '💍', 'محيبس', 'تبادل تخبية والبحث، الاكثر نقاطا يفوز', 'mehibes'),
          tile(c, '🎲', 'السلم والثعبان', 'نرد وسلالم وثعابين، اول من يصل 100 يفوز', 'snakes'),
          const SizedBox(height: 12),
        ],
      ),
    ),
  );
}

Future<void> startChallengeFlow(
  BuildContext context, {
  required String number,
  required String name,
}) async {
  final nav = Navigator.of(context);
  final messenger = ScaffoldMessenger.of(context);
  void say(String t) => messenger.showSnackBar(SnackBar(content: Text(t)));

  final type = await pickGameSheet(context);
  if (type == null) return;

  try {
    var data = <String, dynamic>{};
    if (type == 'trivia') {
      final qs = await pickTriviaQuestions();
      if (qs.length < 5) {
        say('تعذر تحميل الاسئلة، حاول مرة ثانية');
        return;
      }
      data = {'questions': qs};
    } else if (type == 'domino') {
      data = DominoLogic.deal(LocalStore.personalNumber, number);
    }
    final ch = await Challenges.create(to: number, type: type, data: data);
    if (ch == null) {
      say('تعذر انشاء التحدي');
      return;
    }
    // رسالة في الدردشة حتى يصل اشعار للصديق
    try {
      await ApiClient.insertRow('messages', {
        'sender_number': LocalStore.personalNumber,
        'receiver_number': number,
        'content': '🎮 تحداك بلعبة ${gameTitleOf(type)} - افتح التطبيق وقبل التحدي',
        'message_type': 'text',
        'is_read': false,
      });
    } catch (_) {}
    nav.push(
      MaterialPageRoute(
        builder: (_) => ChallengeWaitScreen(
          challenge: ch,
          opponentNumber: number,
          opponentName: name,
        ),
      ),
    );
  } catch (e) {
    say('تعذر ارسال التحدي، تاكد من تشغيل كود SQL الخاص بالتحديات\n$e');
  }
}

class ChallengePickerScreen extends StatelessWidget {
  const ChallengePickerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final friends = LocalStore.contacts
        .where((f) => '${f['friend_number']}' != kSystemNumber)
        .toList();
    return GameScaffold(
      title: 'العب مع صديق',
      child: friends.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'اضف اصدقاء اولا من تبويب الاصدقاء، ثم تحداهم من هنا',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 15),
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text(
                    'اختر الصديق الذي تريد تحديه',
                    style: TextStyle(
                      color: kGoldLight,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                for (final f in friends)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GestureDetector(
                      onTap: () => startChallengeFlow(
                        context,
                        number: '${f['friend_number']}',
                        name: '${f['name'] ?? 'صديق'}',
                      ),
                      child: GlassCard(
                        child: Row(
                          children: [
                            UserAvatar(photo: '${f['photo'] ?? ''}'),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                '${f['name'] ?? 'صديق'}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            const Icon(Icons.sports_esports, color: kGoldLight),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}

// ---- شاشة انتظار قبول التحدي (عند المتحدي) ----
class ChallengeWaitScreen extends StatefulWidget {
  final Map challenge;
  final String opponentNumber;
  final String opponentName;
  const ChallengeWaitScreen({
    super.key,
    required this.challenge,
    required this.opponentNumber,
    required this.opponentName,
  });

  @override
  State<ChallengeWaitScreen> createState() => _ChallengeWaitScreenState();
}

class _ChallengeWaitScreenState extends State<ChallengeWaitScreen> {
  Timer? _t;
  int _left = kInviteSeconds;
  int _tick = 0;
  bool _busy = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _done) return;
      _tick++;
      setState(() => _left--);
      if (_left <= 0) {
        _expire();
        return;
      }
      if (_tick % 2 == 0) _poll();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _expire() async {
    if (_done) return;
    _done = true;
    _t?.cancel();
    try {
      await Challenges.patch(widget.challenge['id'], {'status': 'expired'});
    } catch (_) {}
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('${widget.opponentName} لم يرد على التحدي')),
    );
    Navigator.pop(context);
  }

  Future<void> _cancel() async {
    if (_done) return;
    _done = true;
    _t?.cancel();
    try {
      await Challenges.patch(widget.challenge['id'], {'status': 'cancelled'});
    } catch (_) {}
    if (mounted) Navigator.pop(context);
  }

  Future<void> _poll() async {
    if (_busy || _done) return;
    _busy = true;
    try {
      final c = await Challenges.get(widget.challenge['id']);
      final st = (c?['status'] ?? '').toString();
      if (c != null && mounted && !_done) {
        if (st == 'accepted') {
          _done = true;
          _t?.cancel();
          Navigator.pushReplacement(
            context,
            MaterialPageRoute(
              builder: (_) => buildChallengeGame(
                c,
                iAmChallenger: true,
                oppNumber: widget.opponentNumber,
                oppName: widget.opponentName,
              ),
            ),
          );
        } else if (st == 'declined') {
          _done = true;
          _t?.cancel();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('${widget.opponentName} رفض التحدي')),
          );
          Navigator.pop(context);
        }
      }
    } catch (_) {}
    _busy = false;
  }

  @override
  Widget build(BuildContext context) {
    final type = '${widget.challenge['game_type']}';
    return GameScaffold(
      title: 'بانتظار الرد',
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              glowCircle(
                  type == 'trivia'
                      ? '🧠'
                      : (type == 'mehibes' ? '💍' : '❌'),
                  size: 96),
              const SizedBox(height: 18),
              Text(
                'ارسلت تحديا الى ${widget.opponentName}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'لعبة ${gameTitleOf(type)}',
                style: const TextStyle(color: kGoldLight, fontSize: 16),
              ),
              const SizedBox(height: 22),
              const CircularProgressIndicator(color: kGoldLight),
              const SizedBox(height: 14),
              Text(
                'ينتهي التحدي خلال $_left ثانية',
                style: const TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 26),
              goldButton('الغاء التحدي', _cancel, icon: Icons.close),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- X - O بين لاعبين ----
List<int> _xoWinLine(List<String> b) {
  const lines = [
    [0, 1, 2],
    [3, 4, 5],
    [6, 7, 8],
    [0, 3, 6],
    [1, 4, 7],
    [2, 5, 8],
    [0, 4, 8],
    [2, 4, 6],
  ];
  for (final l in lines) {
    if (b[l[0]] != '' && b[l[0]] == b[l[1]] && b[l[1]] == b[l[2]]) {
      return List<int>.from(l);
    }
  }
  return <int>[];
}

class XoVsScreen extends StatefulWidget {
  final Map challenge;
  final bool iAmChallenger;
  final String oppNumber;
  final String oppName;
  const XoVsScreen({
    super.key,
    required this.challenge,
    required this.iAmChallenger,
    required this.oppNumber,
    required this.oppName,
  });

  @override
  State<XoVsScreen> createState() => _XoVsScreenState();
}

class _XoVsScreenState extends State<XoVsScreen> {
  List<String> _board = List.filled(9, '');
  List<int> _win = [];
  String _turn = '';
  String _winner = '';
  bool _over = false;
  bool _sending = false;
  bool _busy = false;
  Timer? _timer;
  final String _me = LocalStore.personalNumber;

  String get _id => '${widget.challenge['id']}';
  String get _myMark => widget.iAmChallenger ? 'X' : 'O';

  @override
  void initState() {
    super.initState();
    _apply(widget.challenge);
    _timer = Timer.periodic(const Duration(milliseconds: 1500), (_) => _poll());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _apply(Map c) {
    if (_sending) return;
    final gdRaw = c['game_data'];
    final gd = gdRaw is Map ? Map<String, dynamic>.from(gdRaw) : <String, dynamic>{};
    var b = List<String>.filled(9, '');
    if (gd['board'] is List && (gd['board'] as List).length == 9) {
      b = (gd['board'] as List).map((e) => '$e').toList();
    }
    final line = <int>[];
    if (gd['line'] is List) {
      for (final e in gd['line'] as List) {
        final n = int.tryParse('$e');
        if (n != null) line.add(n);
      }
    }
    final turn = (c['current_turn'] ?? '').toString();
    final winner = (c['winner_number'] ?? '').toString();
    final finished = (c['status'] ?? '').toString() == 'finished';
    final oldCount = _board.where((e) => e != '').length;
    final newCount = b.where((e) => e != '').length;
    if (!mounted) return;
    final wasOver = _over;
    setState(() {
      _board = b;
      _win = line;
      _turn = turn;
      _winner = winner;
      _over = finished;
    });
    if (newCount > oldCount && turn == _me && !finished) {
      HapticFeedback.mediumImpact();
      Sfx.play(SfxKind.pop);
    }
    if (finished && !wasOver) {
      if (winner == _me) {
        Sfx.play(SfxKind.win);
      } else if (winner == 'draw') {
        Sfx.play(SfxKind.draw);
      } else {
        Sfx.play(SfxKind.lose);
      }
    }
    if (finished) _timer?.cancel();
  }

  Future<void> _poll() async {
    if (_busy || _sending || _over) return;
    _busy = true;
    try {
      final c = await Challenges.get(_id);
      if (c != null && mounted) _apply(c);
    } catch (_) {}
    _busy = false;
  }

  Future<void> _tap(int i) async {
    if (_sending || _over || _turn != _me || _board[i] != '') return;
    final old = List<String>.from(_board);
    final nb = List<String>.from(_board);
    nb[i] = _myMark;
    Sfx.play(SfxKind.tap);
    final line = _xoWinLine(nb);
    final full = !nb.contains('');
    String winner = '';
    if (line.isNotEmpty) {
      winner = _me;
    } else if (full) {
      winner = 'draw';
    }
    if (winner.isNotEmpty) {
      Sfx.play(winner == _me ? SfxKind.win : SfxKind.draw);
    }
    setState(() {
      _sending = true;
      _board = nb;
      _win = line;
      _turn = widget.oppNumber;
      if (winner.isNotEmpty) {
        _over = true;
        _winner = winner;
      }
    });
    try {
      // الحركة تُنفّذ على الخادم: يتحقق من الدور والخانة ويحسب الفائز بنفسه
      final r = await ApiClient.rpc('iq_xo_move', {
        'p_token': LocalStore.token,
        'p_challenge':
            int.tryParse(_id) ?? widget.challenge['id'],
        'p_cell': i,
      });
      if (r is Map && r['error'] == null && r['board'] is List) {
        final sb = <String>[];
        for (final e in (r['board'] as List)) {
          sb.add('$e');
        }
        final sLine = <int>[];
        if (r['line'] is List) {
          for (final e in (r['line'] as List)) {
            final n = int.tryParse('$e');
            if (n != null) sLine.add(n);
          }
        }
        final sWinner = '${r['winner'] ?? ''}';
        if (mounted) {
          setState(() {
            if (sb.length == 9) _board = sb;
            _win = sLine;
            if (sWinner.isNotEmpty) {
              _over = true;
              _winner = sWinner;
            }
          });
        }
      } else {
        throw const FormatException('bad rpc result');
      }
    } catch (_) {
      // طريقة قديمة احتياطية اذا لم تكن دالة الخادم مثبتة بعد
      final body = <String, dynamic>{
        'game_data': {'board': nb, 'line': line},
        'current_turn': widget.oppNumber,
      };
      if (winner.isNotEmpty) {
        body['status'] = 'finished';
        body['winner_number'] = winner;
        body['finished_at'] = DateTime.now().toUtc().toIso8601String();
      }
      try {
        await Challenges.patch(widget.challenge['id'], body);
      } catch (e) {
        if (mounted) {
          setState(() {
            _board = old;
            _win = [];
            _turn = _me;
            _over = false;
            _winner = '';
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر ارسال الحركة، حاول مرة ثانية')),
          );
        }
      }
    }
    _sending = false;
    if (_over) _timer?.cancel();
  }

  Future<void> _forfeit() async {
    if (_over) return;
    try {
      await ApiClient.rpc('iq_game_forfeit', {
        'p_token': LocalStore.token,
        'p_challenge':
            int.tryParse(_id) ?? widget.challenge['id'],
      });
    } catch (_) {
      try {
        await Challenges.patch(widget.challenge['id'], {
          'status': 'finished',
          'winner_number': widget.oppNumber,
          'finished_at': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (_) {}
    }
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('الانسحاب من اللعبة؟'),
        content: const Text('اذا انسحبت سيفوز صديقك.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('كمّل'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('انسحب'),
          ),
        ],
      ),
    );
    if (leave == true) {
      await _forfeit();
      if (mounted) Navigator.pop(context);
    }
  }

  Widget _mark(int i) {
    final v = _board[i];
    if (v == '') return const SizedBox.expand();
    return TweenAnimationBuilder<double>(
      key: ValueKey('vm$i$v'),
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOut,
      builder: (_, t, __) => CustomPaint(
        size: Size.infinite,
        painter: _MarkPainter(v == 'X', t),
      ),
    );
  }

  Widget _boardW() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0E2A6E), Color(0xFF071642)],
        ),
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: kGoldLight, width: 2.2),
        boxShadow: [
          BoxShadow(
            color: kGold.withOpacity(0.35),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: AspectRatio(
        aspectRatio: 1,
        child: LayoutBuilder(
          builder: (ctx, c) {
            final cell = c.maxWidth / 3;
            return Stack(
              children: [
                Positioned.fill(child: CustomPaint(painter: _XoGridPainter())),
                for (int i = 0; i < 9; i++)
                  Positioned(
                    left: (i % 3) * cell,
                    top: (i ~/ 3) * cell,
                    width: cell,
                    height: cell,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _tap(i),
                      child: _mark(i),
                    ),
                  ),
                if (_win.length == 3)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: TweenAnimationBuilder<double>(
                        key: ValueKey('vw${_win.join()}'),
                        tween: Tween(begin: 0.0, end: 1.0),
                        duration: const Duration(milliseconds: 550),
                        builder: (_, t, __) => CustomPaint(
                          painter: _WinLinePainter(_win, t),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _who(String label, String mark, bool active, Color col) {
    return Expanded(
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [
              col.withOpacity(active ? 0.35 : 0.12),
              col.withOpacity(active ? 0.15 : 0.05),
            ],
          ),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? col : Colors.white24,
            width: active ? 2 : 1,
          ),
        ),
        child: Column(
          children: [
            Text(
              mark,
              style: TextStyle(
                fontSize: 30,
                fontWeight: FontWeight.bold,
                color: col,
              ),
            ),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white70, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  String get _statusText {
    if (_over) {
      if (_winner == _me) return 'فزت! 🎉';
      if (_winner == 'draw') return 'تعادل 🤝';
      return '${widget.oppName} فاز';
    }
    return _turn == _me ? 'دورك الان ($_myMark)' : 'بانتظار ${widget.oppName}...';
  }

  @override
  Widget build(BuildContext context) {
    final myCol = _myMark == 'X' ? kGoldLight : kTurquoise;
    final oppCol = _myMark == 'X' ? kTurquoise : kGoldLight;
    final oppMark = _myMark == 'X' ? 'O' : 'X';
    return PopScope(
      canPop: _over,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: GameScaffold(
        title: 'X - O ضد ${widget.oppName}',
        child: Stack(
          children: [
            ListView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 24),
              children: [
                Row(
                  children: [
                    _who('أنت', _myMark, !_over && _turn == _me, myCol),
                    const SizedBox(width: 12),
                    _who(widget.oppName, oppMark, !_over && _turn != _me, oppCol),
                  ],
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    _statusText,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 380),
                    child: _boardW(),
                  ),
                ),
                const SizedBox(height: 22),
                if (_over)
                  goldButton('رجوع', () => Navigator.pop(context),
                      icon: Icons.arrow_back),
              ],
            ),
            if (_over && _winner == _me)
              const Positioned.fill(child: IgnorePointer(child: ConfettiBurst())),
          ],
        ),
      ),
    );
  }
}

// ---- بنك المعلومات بين لاعبين ----
class TriviaVsScreen extends StatefulWidget {
  final Map challenge;
  final String oppNumber;
  final String oppName;
  const TriviaVsScreen({
    super.key,
    required this.challenge,
    required this.oppNumber,
    required this.oppName,
  });

  @override
  State<TriviaVsScreen> createState() => _TriviaVsScreenState();
}

class _TriviaVsScreenState extends State<TriviaVsScreen> {
  static const int _perQ = 15;

  List<Map<String, dynamic>> _qs = [];
  List<List<String>> _opts = [];
  int _i = 0;
  int _left = _perQ;
  int? _picked;
  int _myScore = 0;
  int _myRight = 0;
  bool _finished = false;
  bool _ended = false;
  bool _busy = false;
  int _oppCount = 0;
  int _oppScore = 0;
  DateTime? _finishedAt;
  Timer? _qTimer;
  Timer? _pollTimer;
  final List<Map<String, dynamic>> _unsent = [];
  final String _me = LocalStore.personalNumber;

  @override
  void initState() {
    super.initState();
    final gd = widget.challenge['game_data'];
    final raw = (gd is Map && gd['questions'] is List)
        ? gd['questions'] as List
        : <dynamic>[];
    _qs = raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    _opts = _qs.map((q) {
      final o = <String>['${q['c']}', ...((q['w'] as List).map((e) => '$e'))];
      o.shuffle(_mpRng);
      return o;
    }).toList();
    if (_qs.isEmpty) {
      _ended = true;
    } else {
      _startQ();
    }
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
  }

  @override
  void dispose() {
    _qTimer?.cancel();
    _pollTimer?.cancel();
    super.dispose();
  }

  void _startQ() {
    _qTimer?.cancel();
    setState(() {
      _left = _perQ;
      _picked = null;
    });
    _qTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted || _picked != null) return;
      if (_left <= 1) {
        setState(() => _left = 0);
        _answer(-1);
      } else {
        setState(() => _left--);
      }
    });
  }

  Future<void> _answer(int idx) async {
    if (_picked != null || _i >= _qs.length) return;
    _qTimer?.cancel();
    final opts = _opts[_i];
    final ok = idx >= 0 && opts[idx] == '${_qs[_i]['c']}';
    final pts = ok ? 10 + _left : 0;
    Sfx.play(ok ? SfxKind.good : SfxKind.bad);
    setState(() {
      _picked = idx;
      if (ok) {
        _myScore += pts;
        _myRight++;
      }
    });
    await _sendGradedMove(idx, opts, ok, pts);
    Future.delayed(const Duration(milliseconds: 1300), _next);
  }

  // يرسل الاجابة للخادم لِيُصحّحها ويُسجّل النقاط بنفسه (حماية من التلاعب بالنقاط)
  // اذا لم تكن دالة الخادم مثبتة بعد يعود للطريقة القديمة تلقائيًا
  Future<void> _sendGradedMove(int idx, List<String> opts, bool ok, int pts) async {
    try {
      final r = await ApiClient.rpc('iq_trivia_move', {
        'p_token': LocalStore.token,
        'p_challenge':
            int.tryParse('${widget.challenge['id']}') ?? widget.challenge['id'],
        'p_qi': _i,
        'p_question': '${_qs[_i]['q']}',
        'p_answer': idx >= 0 ? opts[idx] : '',
        'p_left': _left,
      });
      if (r is Map && r['ok'] != null && r['error'] == null) {
        final sOk = r['ok'] == true;
        final sPts = int.tryParse('${r['pts']}') ?? pts;
        if (mounted && (sOk != ok || sPts != pts)) {
          setState(() {
            if (sOk && !ok) _myRight++;
            if (!sOk && ok) _myRight--;
            _myScore += sPts - pts;
          });
        }
        return;
      }
      throw const FormatException('bad rpc result');
    } catch (_) {
      _sendMove(_i, {
        'q': _i,
        'ans': idx >= 0 ? opts[idx] : '',
        'ok': ok,
        'pts': pts,
      });
    }
  }

  void _sendMove(int qi, Map<String, dynamic> md) {
    final row = {
      'challenge_id': int.tryParse('${widget.challenge['id']}') ??
          widget.challenge['id'],
      'player_number': _me,
      'move_data': md,
      'turn_number': qi,
    };
    _unsent.add(row);
    _flush();
  }

  Future<void> _flush() async {
    for (final m in List<Map<String, dynamic>>.from(_unsent)) {
      try {
        await ApiClient.insertRow('game_moves', m);
        _unsent.remove(m);
      } catch (_) {
        break;
      }
    }
  }

  void _next() {
    if (!mounted) return;
    if (_i + 1 >= _qs.length) {
      _qTimer?.cancel();
      setState(() {
        _finished = true;
        _finishedAt = DateTime.now();
      });
      _poll();
      return;
    }
    setState(() => _i++);
    _startQ();
  }

  Future<void> _poll() async {
    if (_busy) return;
    _busy = true;
    try {
      await _flush();
      final rows = await ApiClient.getRows('game_moves', {
        'select': 'player_number,move_data,turn_number',
        'challenge_id': 'eq.${widget.challenge['id']}',
      });
      final opp = <int, int>{};
      for (final r in rows) {
        final m = r as Map;
        if ('${m['player_number']}' == _me) continue;
        final qi = int.tryParse('${m['turn_number']}') ?? -1;
        final md = m['move_data'];
        final pts = md is Map ? (int.tryParse('${md['pts']}') ?? 0) : 0;
        if (qi >= 0) opp[qi] = pts;
      }
      _oppCount = opp.length;
      _oppScore = opp.values.fold(0, (a, b) => a + b);
      if (mounted) setState(() {});
      if (_finished && !_ended) {
        final waited =
            DateTime.now().difference(_finishedAt ?? DateTime.now()).inSeconds;
        if (_oppCount >= _qs.length || waited >= 90) await _finish();
      }
    } catch (_) {}
    _busy = false;
  }

  Future<void> _finish() async {
    if (_ended) return;
    if (mounted) setState(() => _ended = true);
    _pollTimer?.cancel();
    final winner = _myScore > _oppScore
        ? _me
        : (_myScore < _oppScore ? widget.oppNumber : 'draw');
    Sfx.play(winner == _me
        ? SfxKind.win
        : (winner == 'draw' ? SfxKind.draw : SfxKind.lose));
    try {
      await Challenges.patch(widget.challenge['id'], {
        'status': 'finished',
        'winner_number': winner,
        'finished_at': DateTime.now().toUtc().toIso8601String(),
      });
    } catch (_) {}
  }

  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('الخروج من التحدي؟'),
        content: const Text('اذا خرجت ستُحتسب نقاطك الحالية فقط.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(d, false),
            child: const Text('كمّل'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(d, true),
            child: const Text('خروج'),
          ),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.pop(context);
  }

  Widget _chip(String t, {Color col = kGoldLight}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: col.withOpacity(0.7)),
        ),
        child: Text(
          t,
          style: TextStyle(
            color: col,
            fontWeight: FontWeight.bold,
            fontSize: 13,
          ),
        ),
      );

  Widget _optBtn(int k) {
    final q = _qs[_i];
    final text = _opts[_i][k];
    final isCorrect = text == '${q['c']}';
    var bg = Colors.white.withOpacity(0.12);
    var bd = kGoldLight.withOpacity(0.55);
    if (_picked != null) {
      if (isCorrect) {
        bg = const Color(0xFF1E8E5A).withOpacity(0.55);
        bd = const Color(0xFF4ADE80);
      } else if (_picked == k) {
        bg = const Color(0xFFC62828).withOpacity(0.55);
        bd = const Color(0xFFFF6B6B);
      }
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        onTap: _picked == null ? () => _answer(k) : null,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 14),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: bd, width: 1.8),
          ),
          child: Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ),
    );
  }

  Widget _quiz() {
    final q = _qs[_i];
    final low = _left <= 5;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _chip('السؤال ${_i + 1} / ${_qs.length}'),
            _chip('نقاطك: $_myScore'),
            _chip('$_left ث', col: low ? const Color(0xFFFF6B6B) : kTurquoise),
          ],
        ),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: _left / _perQ,
            minHeight: 6,
            backgroundColor: Colors.white12,
            color: low ? const Color(0xFFFF6B6B) : kTurquoise,
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: Text(
            '${widget.oppName}: $_oppCount/${_qs.length} • $_oppScore نقطة',
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
        ),
        const SizedBox(height: 12),
        GlassCard(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              if ('${q['cat']}'.isNotEmpty)
                Text(
                  '${q['cat']}',
                  style: const TextStyle(color: kGoldLight, fontSize: 13),
                ),
              const SizedBox(height: 8),
              Text(
                '${q['q']}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        for (int k = 0; k < _opts[_i].length; k++) _optBtn(k),
      ],
    );
  }

  Widget _waiting() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            glowCircle('⏳', size: 90),
            const SizedBox(height: 16),
            Text(
              'انهيت اسئلتك: $_myScore نقطة',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'بانتظار ${widget.oppName}: $_oppCount / ${_qs.length}',
              style: const TextStyle(color: kGoldLight, fontSize: 16),
            ),
            const SizedBox(height: 20),
            const CircularProgressIndicator(color: kGoldLight),
            const SizedBox(height: 22),
            goldButton('انهاء الان واعلان النتيجة', _finish, icon: Icons.flag),
          ],
        ),
      ),
    );
  }

  Widget _result() {
    final win = _myScore > _oppScore;
    final draw = _myScore == _oppScore;
    return Stack(
      children: [
        Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                glowCircle(win ? '🏆' : (draw ? '🤝' : '💪'), size: 100),
                const SizedBox(height: 16),
                Text(
                  win
                      ? 'فزت على ${widget.oppName}!'
                      : (draw ? 'تعادل!' : '${widget.oppName} فاز هالمرة'),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 14),
                _chip('نقاطك: $_myScore  (اجابات صحيحة: $_myRight)'),
                const SizedBox(height: 8),
                _chip('${widget.oppName}: $_oppScore', col: kTurquoise),
                const SizedBox(height: 26),
                goldButton('رجوع', () => Navigator.pop(context),
                    icon: Icons.arrow_back),
              ],
            ),
          ),
        ),
        if (win) const Positioned.fill(child: IgnorePointer(child: ConfettiBurst())),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;
    if (_ended) {
      body = _result();
    } else if (_finished) {
      body = _waiting();
    } else if (_qs.isEmpty) {
      body = const Center(
        child: Text(
          'تعذر تحميل اسئلة التحدي',
          style: TextStyle(color: Colors.white70),
        ),
      );
    } else {
      body = _quiz();
    }
    return PopScope(
      canPop: _ended,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmLeave();
      },
      child: GameScaffold(
        title: 'تحدي ضد ${widget.oppName}',
        child: body,
      ),
    );
  }
}

// ---------------------- رمز "صديقي يكتب الان" ----------------------
// ورقة بسطورها وفوقها يد تمسك قلماً أزرق وتكتب (يظهر فقط اثناء كتابة الصديق)
class TypingPen extends StatefulWidget {
  const TypingPen({super.key});
  @override
  State<TypingPen> createState() => _TypingPenState();
}

class _TypingPenState extends State<TypingPen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 38,
        height: 38,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, __) =>
              CustomPaint(painter: _TypingPenPainter(_c.value)),
        ),
      );
}

class _TypingPenPainter extends CustomPainter {
  final double t; // 0..1
  _TypingPenPainter(this.t);

  static const _navy = Color(0xFF1B2F5E);
  static const _skin = Color(0xFFFBB98A);

  Paint _fill(Color c) => Paint()..color = c;
  Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  @override
  void paint(Canvas canvas, Size size) {
    // الرسم بإحداثيات الصورة الاصلية (حوالي 660 x 660) ثم يُصغَّر
    canvas.save();
    canvas.scale(size.width / 660);
    canvas.translate(-180, -190);

    // ---- الورقة ----
    final paper = Path()
      ..moveTo(190, 295)
      ..lineTo(495, 212)
      ..lineTo(598, 275)
      ..lineTo(700, 712)
      ..lineTo(318, 805)
      ..close();
    canvas.drawPath(paper, _fill(const Color(0xFFEAF2F8)));
    // طيّة الزاوية
    final fold = Path()
      ..moveTo(495, 212)
      ..lineTo(598, 275)
      ..lineTo(515, 296)
      ..close();
    canvas.drawPath(fold, _fill(const Color(0xFFC6D7E2)));
    canvas.drawPath(paper, _line(_navy, 14));

    // ---- السطور ----
    final txt = _line(const Color(0xFF8DB8C8), 13);
    for (final l in const [
      [262, 360, 408, 328],
      [280, 435, 558, 368],
      [288, 468, 566, 404],
      [298, 505, 575, 440],
      [308, 543, 525, 492],
      [318, 580, 490, 538],
      [326, 616, 437, 590],
    ]) {
      canvas.drawLine(Offset(l[0].toDouble(), l[1].toDouble()),
          Offset(l[2].toDouble(), l[3].toDouble()), txt);
    }

    // ---- الخط الذي يُكتب الان (يطول ويقصر مع حركة القلم) ----
    final wave = sin(2 * pi * t);
    final squiggle = Path()
      ..moveTo(350, 716)
      ..cubicTo(380, 690, 410, 702, 440, 690);
    final m = squiggle.computeMetrics().first;
    final prog = 0.55 + 0.45 * ((wave + 1) / 2);
    canvas.drawPath(m.extractPath(0, m.length * prog), _line(_navy, 12));

    // ---- القلم واليد (يتحركان قليلاً) ----
    canvas.translate(30 * wave, 8 * sin(4 * pi * t));

    const tip = Offset(452, 688);
    const top = Offset(742, 356);
    Offset at(double k) => Offset.lerp(tip, top, k)!;
    // جسم القلم
    final butt = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.butt;
    canvas.drawLine(at(0.12), top, butt..color = _navy..strokeWidth = 66);
    canvas.drawCircle(top, 33, _fill(_navy));
    canvas.drawLine(
        at(0.12), top, butt..color = const Color(0xFF3F76C8)..strokeWidth = 50);
    canvas.drawCircle(top, 25, _fill(const Color(0xFF3F76C8)));
    // حلقتان ذهبية وبرتقالية
    canvas.drawLine(at(0.58), at(0.64), butt..color = const Color(0xFFE6A02A)..strokeWidth = 52);
    canvas.drawLine(at(0.9), at(0.94), butt..color = const Color(0xFFF5A623)..strokeWidth = 50);
    // رأس القلم
    final nib = Path()
      ..moveTo(452, 688)
      ..lineTo(466, 636)
      ..lineTo(506, 664)
      ..close();
    canvas.drawPath(nib, _fill(const Color(0xFFF6B14A)));
    canvas.drawPath(nib, _line(_navy, 12));

    // ---- اليد ----
    final hand = Path()
      ..moveTo(478, 590)
      ..cubicTo(480, 540, 520, 478, 570, 468)
      ..lineTo(615, 462)
      ..cubicTo(640, 462, 665, 464, 690, 468)
      ..cubicTo(740, 490, 800, 550, 838, 586)
      ..lineTo(806, 706)
      ..cubicTo(770, 700, 720, 695, 690, 688)
      ..cubicTo(650, 690, 630, 682, 612, 672)
      ..cubicTo(590, 684, 560, 682, 548, 655)
      ..cubicTo(530, 665, 510, 640, 520, 620)
      ..cubicTo(495, 625, 470, 610, 478, 590)
      ..close();
    canvas.drawPath(hand, _fill(_skin));
    canvas.drawPath(hand, _line(_navy, 12));
    // الابهام
    final thumb = Path()
      ..moveTo(528, 598)
      ..cubicTo(570, 594, 620, 592, 668, 580);
    canvas.drawPath(thumb, _line(_navy, 52));
    canvas.drawPath(thumb, _line(_skin, 40));
    // خطوط الاصابع
    final f = _line(_navy, 9);
    canvas.drawPath(
        Path()
          ..moveTo(556, 622)
          ..quadraticBezierTo(566, 645, 560, 662),
        f);
    canvas.drawPath(
        Path()
          ..moveTo(592, 625)
          ..quadraticBezierTo(604, 646, 598, 666),
        f);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _TypingPenPainter o) => o.t != t;
}
