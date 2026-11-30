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

import 'games/bubble_shooter_multiplayer.dart';
import 'games/letter_sort_multiplayer.dart';
import 'games/multiplayer_game_screen.dart';
import 'games/tictactoe_multiplayer.dart';
import 'games/trivia_multiplayer.dart';
import 'games/word_chain_multiplayer.dart';

const List<String> kApiBaseUrls = [
  'https://iq-api.a00072288.workers.dev',
  'https://tfcpkoozqttdzligfizu.supabase.co',
];
const String kTablePrefix = 'iq_';
const String kApiAnonKey = 'sb_publishable_nbqpxqvicOkjDlrtQmbrug_J0r557Sv';
const String kArabicFont = 'Noto Naskh Arabic';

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
  colors: [kNight, kRoyal, Color(0xFF2858C8)],
);
const LinearGradient kGoldGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFFFE599), kGoldLight, kGold, kGoldDeep],
);
const LinearGradient kMineGradient = LinearGradient(
  begin: Alignment.topRight,
  end: Alignment.bottomLeft,
  colors: [Color(0xFF00D4B8), Color(0xFF009688)],
);

Color shadeColor(Color c, double amt) {
  final hsl = HSLColor.fromColor(c);
  return hsl.withLightness((hsl.lightness + amt).clamp(0.0, 1.0)).toColor();
}

Route<T> iqRoute<T>(Widget page, {int ms = 320}) {
  return PageRouteBuilder<T>(
    transitionDuration: Duration(milliseconds: ms),
    reverseTransitionDuration: Duration(milliseconds: (ms * 0.8).round()),
    pageBuilder: (_, __, ___) => page,
    transitionsBuilder: (_, anim, __, child) {
      final curved = CurvedAnimation(parent: anim, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.04, 0.02),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

class PressScale extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final double scale;
  const PressScale({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
    this.scale = 0.97,
  });

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onTapDown: widget.onTap != null || widget.onLongPress != null
          ? (_) => setState(() => _down = true)
          : null,
      onTapUp: (_) => setState(() => _down = false),
      onTapCancel: () => setState(() => _down = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _down ? widget.scale : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOut,
        child: widget.child,
      ),
    );
  }
}

class GeoPatternPainter extends CustomPainter {
  final Color color;
  final double cell;
  GeoPatternPainter({required this.color, this.cell = 46});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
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
    this.color = const Color(0x1CFFFFFF),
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
        boxShadow: [
          BoxShadow(
            color: kGold.withOpacity(0.35),
            blurRadius: 18,
            offset: const Offset(0, 6),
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
              padding: const EdgeInsets.all(3.5),
              child: ClipPath(
                clipper: ArchClipper(),
                child: Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Colors.white, Color(0xFFFFFCF5)],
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

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Container(
              height: 1.3,
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [Color(0x00D9A441), kGold],
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              color: kGoldLight,
              shape: BoxShape.circle,
              border: Border.all(color: kGoldDeep, width: 1.2),
            ),
            child: Center(
              child: Transform.rotate(
                angle: pi / 4,
                child: Container(width: 5, height: 5, color: kRoyal),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 1.3,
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
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x281B3A8F),
            blurRadius: 12,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topRight,
            end: Alignment.bottomLeft,
            colors: [Colors.white, Color(0xFFFFFDF8)],
          ),
          borderRadius: BorderRadius.circular(18.4),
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
    return PressScale(
      onTap: onPressed,
      child: Opacity(
        opacity: onPressed == null ? 0.72 : 1,
        child: Container(
          width: double.infinity,
          height: 55,
          decoration: BoxDecoration(
            gradient: kHeaderGradient,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: kGoldLight, width: 1.6),
            boxShadow: const [
              BoxShadow(
                color: Color(0x451B3A8F),
                blurRadius: 14,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: Center(
            child: loading
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(
                      color: kGoldLight,
                      strokeWidth: 2.5,
                    ),
                  )
                : Text(
                    label,
                    style: const TextStyle(
                      fontFamily: kArabicFont,
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.4,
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
    title: DefaultTextStyle.merge(
      style: const TextStyle(fontFamily: kArabicFont),
      child: title,
    ),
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
            height: 3.2,
            decoration: const BoxDecoration(gradient: kGoldGradient),
          ),
        ),
      ],
    ),
  );
}

InputDecoration iqInput(String hint, {Widget? suffix}) {
  OutlineInputBorder b(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(15),
        borderSide: BorderSide(color: c, width: w),
      );
  return InputDecoration(
    hintText: hint,
    hintStyle: const TextStyle(fontFamily: kArabicFont, fontSize: 13.5),
    filled: true,
    fillColor: Colors.white,
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    border: b(kGold, 1),
    enabledBorder: b(kGold.withOpacity(0.65), 1.1),
    focusedBorder: b(kRoyal, 1.9),
  );
}

Widget iqLabel(String t) => Align(
      alignment: Alignment.centerRight,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 7),
        child: Text(
          t,
          style: const TextStyle(
            fontFamily: kArabicFont,
            fontSize: 15.5,
            fontWeight: FontWeight.bold,
            color: kRoyal,
          ),
        ),
      ),
    );

const int kOfflineAfterSeconds = 20;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ShlonkumApp());
}

// ===================== الاشعارات =====================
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

// ===================== عميل الاتصال بالخادم =====================
class ApiClient {
  static int _preferred = 0;
  static int get preferredIndex => _preferred;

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
        } else if (method == 'DELETE') {
          req = http.delete(uri, headers: _headers);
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
    return decoded is List ? decoded : [];
  }

  static Future<void> insertRow(String table, Object body) async {
    final res = await _request('POST', table, null, body: body);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}: ${res.body}');
    }
  }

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

  static Future<void> deleteRows(
    String table,
    Map<String, String> query,
  ) async {
    final res = await _request('DELETE', table, query);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('HTTP ${res.statusCode}: ${res.body}');
    }
  }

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

  // --- دوال الألعاب المتعددة اللاعبين ---
  static Future> createChallenge({
    required String challengerNumber,
    required String challengedNumber,
    required String gameType,
    Map<String, dynamic>? initialGameData,
  }) async {
    final rows = await insertReturning('game_challenges', {
      'challenger_number': challengerNumber,
      'challenged_number': challengedNumber,
      'game_type': gameType,
      'status': 'pending',
      'game_data': initialGameData ?? <String, dynamic>{},
      'current_turn': challengerNumber,
    });
    return rows.isNotEmpty
        ? Map<String, dynamic>.from(rows.first as Map)
        : <String, dynamic>{};
  }

  static Future<void> acceptChallenge(String id, String playerNumber) async {
    await updateRows(
      'game_challenges',
      {'id': 'eq.$id'},
      {
        'status': 'accepted',
        'current_turn': playerNumber,
      },
    );
  }

  static Future<void> declineChallenge(String id) async {
    await updateRows(
      'game_challenges',
      {'id': 'eq.$id'},
      {'status': 'declined'},
    );
  }

  static Future<void> finishChallenge({
    required String challengeId,
    required String winnerNumber,
    required Map<String, dynamic> finalGameData,
  }) async {
    await updateRows(
      'game_challenges',
      {'id': 'eq.$challengeId'},
      {
        'status': 'finished',
        'winner_number': winnerNumber,
        'game_data': finalGameData,
        'finished_at': DateTime.now().toUtc().toIso8601String(),
      },
    );
  }

  static Future?> getChallenge(String id) async {
    final rows = await getRows('game_challenges', {
      'id': 'eq.$id',
      'limit': '1',
    });
    return rows.isNotEmpty ? Map<String, dynamic>.from(rows.first as Map) : null;
  }

  static Future<void> makeMove({
    required String challengeId,
    required String playerNumber,
    required Map<String, dynamic> moveData,
    required int turnNumber,
    required Map<String, dynamic> updatedGameData,
    required String nextTurn,
  }) async {
    final cid = int.tryParse(challengeId);
    if (cid != null) {
      await insertRow('game_moves', {
        'challenge_id': cid,
        'player_number': playerNumber,
        'move_data': moveData,
        'turn_number': turnNumber,
      });
    }
    await updateRows(
      'game_challenges',
      {'id': 'eq.$challengeId'},
      {
        'game_data': updatedGameData,
        'current_turn': nextTurn,
      },
    );
  }
}

bool presenceOnline(Map? p) {
  if (p == null) return false;
  if (p['is_online'] != true) return false;
  final ls = DateTime.tryParse((p['last_seen'] ?? '').toString());
  if (ls == null) return false;
  final now = DateTime.now().toUtc().add(ApiClient.clockOffset);
  return now.difference(ls.toUtc()).inSeconds < kOfflineAfterSeconds;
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

class Alerts {
  static final AudioPlayer _player = AudioPlayer();
  static Uint8List? _wav;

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
  static List<String> notes = [];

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
    await p.setStringList('notes', notes);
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
    notes = p.getStringList('notes') ?? [];
    try {
      final c = p.getString('contacts');
      if (c != null && c.isNotEmpty) contacts = jsonDecode(c) as List;
      final m = p.getString('messages');
      if (m != null && m.isNotEmpty) messages = jsonDecode(m) as List;
    } catch (_) {}
    return personalNumber.length == 9 && name.isNotEmpty;
  }
}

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

  static Future> all() async {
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
    '🤩', '🥳', '🤓', '🧐', '🤠', '🤡', '🥺', '🤯',
  ]),
  EmojiTab('❤️ قلوب وأيدي', [
    '❤️', '💙', '💚', '💛', '🧡', '💜', '🖤', '💔',
    '💕', '💖', '👍', '👎', '👏', '🙏', '🤝', '✌️',
    '👋', '💪', '🤲', '👌', '🙌', '✋', '👀', '🔥',
    '🫶', '🫰', '🤟', '🤙', '✨', '💫', '🌹', '💐',
  ]),
  EmojiTab('🍵 طعام', [
    '☕', '🍵', '🍞', '🍚', '🍗', '🍖', '🍕', '🍔',
    '🍟', '🍉', '🍇', '🍎', '🍌', '🍊', '🍋', '🥛',
    '🍯', '🍰', '🍪', '🍫', '🍦', '🥗', '🌶️', '🍽️',
    '🥐', '🥙', '🧆', '🍮', '🍩', '🍓', '🍒', '🥤',
  ]),
  EmojiTab('⚽ متفرقات', [
    '⚽', '🏀', '🏈', '🎾', '🏐', '🏆', '🥇', '🎮',
    '🎵', '🎶', '🎉', '🎊', '🎁', '🚗', '✈️', '🌙',
    '⭐', '☀️', '🌧️', '🌴', '🕌', '🇮🇶', '📍', '💯',
    '🎯', '🎨', '📸', '💎', '👑', '⚡', '🌈', '🕊️',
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
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [shadeColor(s.color, 0.12), s.color, shadeColor(s.color, -0.14)],
      ),
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: kGoldLight, width: 2),
      boxShadow: [
        BoxShadow(
          color: s.color.withOpacity(0.35),
          blurRadius: 8,
          offset: const Offset(0, 3),
        ),
      ],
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
            fontFamily: kArabicFont,
            color: Colors.white,
            fontSize: 14.5,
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
      height: 285,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.white, Color(0xFFFFFCF4)],
        ),
        border: Border(top: BorderSide(color: kGold, width: 1.6)),
      ),
      child: Column(
        children: [
          SizedBox(
            height: 48,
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
                        style: TextStyle(
                          fontFamily: kArabicFont,
                          fontWeight: FontWeight.bold,
                          color: _tab == i ? kNight : kRoyal,
                        ),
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
                          borderRadius: BorderRadius.circular(10),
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
                        PressScale(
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

class IshtarWatermark extends StatelessWidget {
  const IshtarWatermark({super.key});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: IgnorePointer(
        child: Opacity(
          opacity: 0.10,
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
        fontFamily: kArabicFont,
        primaryColor: kRoyal,
        colorScheme: ColorScheme.fromSeed(seedColor: kRoyal),
        scaffoldBackgroundColor: kBeige,
        snackBarTheme: const SnackBarThemeData(
          backgroundColor: kNight,
          contentTextStyle: TextStyle(
            fontFamily: kArabicFont,
            color: Colors.white,
          ),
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
    await Future.delayed(const Duration(milliseconds: 550));
    final has = await LocalStore.load();
    if (!mounted) return;
    if (has) {
      Navigator.pushReplacement(
        context,
        iqRoute(const Screen4Contacts()),
      );
    } else {
      Navigator.pushReplacement(
        context,
        iqRoute(const Screen1Register()),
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
                      width: 132,
                      height: 152,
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
                        fontFamily: kArabicFont,
                        fontSize: 33,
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
                        color: kGoldLight,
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
  final hasSpecial = p.contains(RegExp(r'[^A-Za-z0-9]'));
  return hasUpper && hasDigit && hasSpecial;
}

String generatePersonalNumber() {
  final r = Random.secure();
  return (100000000 + r.nextInt(900000000)).toString();
}

// ===================== شاشة التسجيل =====================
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

    if (LocalStore.name == name &&
        LocalStore.password == pass &&
        LocalStore.personalNumber.length == 9) {
      num = LocalStore.personalNumber;
      isReturning = true;
    }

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
          num = serverNum;
          LocalStore.status = (rows[0]['status'] ?? '').toString();
          isReturning = true;
        }
      } else if (isReturning) {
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
        if (mounted) {
          setState(() {
            _loading = false;
            _msg =
                'تعذر الاتصال بالخادم. اول تسجيل او الدخول من جهاز جديد يحتاج اتصالا بالخادم. حاول لاحقا.\n$e';
          });
        }
        return;
      }
    }

    LocalStore.name = name;
    LocalStore.password = pass;
    LocalStore.personalNumber = num;
    await LocalStore.save();

    if (!mounted) return;
    setState(() => _loading = false);
    if (isReturning) {
      Navigator.pushReplacement(context, iqRoute(const Screen4Contacts()));
    } else {
      Navigator.pushReplacement(
        context,
        iqRoute(Screen2PersonalNumber(number: num)),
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
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(42)),
                boxShadow: [
                  BoxShadow(
                    color: Color(0x551B3A8F),
                    blurRadius: 18,
                    offset: Offset(0, 7),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(42)),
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
                                fontFamily: kArabicFont,
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'تطبيق تواصل اجتماعي عراقي',
                              style: TextStyle(
                                fontFamily: kArabicFont,
                                fontSize: 17,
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
                                  fontFamily: kArabicFont,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                  color: Colors.white,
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
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: GoldCard(
                padding: const EdgeInsets.all(20),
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
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF8E6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: kGold.withOpacity(0.55)),
                      ),
                      child: const Text(
                        'كلمة المرور يجب ان تكون 8 احرف، وتحتوي على حرف كبير ورقم وحرف خاص',
                        style: TextStyle(
                          fontFamily: kArabicFont,
                          fontSize: 12.5,
                          color: Colors.black54,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                    const SizedBox(height: 22),
                    GradientButton(
                      label: 'تسجيل',
                      loading: _loading,
                      onPressed: _loading ? null : _register,
                    ),
                    if (_msg.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        _msg,
                        style: const TextStyle(color: Colors.red, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                children: [
                  OrnamentDivider(),
                  CreatorWatermark(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===================== شاشة الرقم الشخصي =====================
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
                      fontFamily: kArabicFont,
                      fontSize: 26,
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
                      borderRadius: BorderRadius.circular(15),
                      border: Border.all(color: Colors.red.withOpacity(0.35)),
                    ),
                    child: const Text(
                      'احفظ رقمك الشخصي فمن خلاله تضيف جهات اتصالك ويضيفونك',
                      style: TextStyle(
                        fontFamily: kArabicFont,
                        fontSize: 15,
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
                      borderRadius: BorderRadius.circular(18),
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
                                fontFamily: kArabicFont,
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
                                    fontFamily: kArabicFont,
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
                      iqRoute(const Screen3Profile()),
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

// ===================== شاشة الملف الشخصي =====================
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
    Navigator.pushReplacement(context, iqRoute(const Screen4Contacts()));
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
                PressScale(
                  onTap: _pickPhoto,
                  child: Stack(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          gradient: kGoldGradient,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: kGold.withOpacity(0.35),
                              blurRadius: 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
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
                            gradient: kGoldGradient,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          child: const Icon(
                            Icons.camera_alt,
                            size: 18,
                            color: kNight,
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
                                  fontSize: 19,
                                  fontWeight: FontWeight.bold,
                                  color: kRoyal,
                                ),
                                decoration:
                                    iqInput('اسم المستخدم ( عربي او انكليزي )'),
                              )
                            : Text(
                                LocalStore.name,
                                style: const TextStyle(
                                  fontSize: 19,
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
      loadingBuilder: (c, child, p) => p == null
          ? child
          : _box(const CircularProgressIndicator(strokeWidth: 2)),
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

// ===================== شاشة الاصدقاء والمجموعات والالعاب =====================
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
          'select': 'name,personal_number,is_online,last_seen,status,photo_name',
          'personal_number': 'in.(${nums.join(',')})',
        });
        for (final p in profs) {
          profMap[(p['personal_number'] ?? '').toString()] =
              Map.from(p as Map);
        }
      }

      final merged = [];
      for (final n in nums) {
        final p = profMap[n];
        merged.add({
          'name': (p?['name'] ?? 'صديق').toString(),
          'friend_number': n,
          'is_online': presenceOnline(p),
          'status': (p?['status'] ?? '').toString(),
          'photo': (p?['photo_name'] ?? '').toString(),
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
          boxShadow: [
            BoxShadow(
              color: (online ? Colors.green : Colors.red).withOpacity(0.45),
              blurRadius: 5,
            ),
          ],
        ),
      );

  Widget _emptyNote(String t) => Center(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: GoldCard(
            padding: const EdgeInsets.all(22),
            child: Text(
              t,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.black54, fontSize: 15),
            ),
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
        return PressScale(
          onTap: () async {
            _inChat = true;
            await Navigator.push(
              context,
              iqRoute(
                Screen5Chat(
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
          child: GoldCard(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Stack(
                children: [
                  Container(
                    padding: const EdgeInsets.all(2.2),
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
                      fontWeight: FontWeight.w600,
                      color: online ? Colors.green : Colors.red,
                    ),
                  ),
                ],
              ),
              trailing: _unreadBadge(unread),
            ),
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
          gradient: const LinearGradient(
            colors: [Color(0xFFFF4D4D), Color(0xFFC62828)],
          ),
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
        icon: const Icon(Icons.settings, color: kGoldLight, size: 22),
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: kGold.withOpacity(0.6)),
        ),
        onSelected: (v) async {
          if (v == 1) {
            await Navigator.push(
              context,
              iqRoute(const Screen3Profile(edit: true)),
            );
            if (mounted) setState(() {});
            _load(silent: true);
          } else {
            Navigator.push(context, iqRoute(const NotesScreen()));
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
                Icon(Icons.notes, color: kRoyal, size: 20),
                SizedBox(width: 10),
                Text('الملاحظات'),
              ],
            ),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(
        center: false,
        title: const Text(
          'شلونكم چات',
          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
        ),
        actions: [
          _settingsMenu(),
          const SizedBox(width: 12),
        ],
        bottom: TabBar(
          controller: _tab,
          indicatorColor: kGold,
          labelColor: kGoldLight,
          unselectedLabelColor: Colors.white70,
          labelStyle: const TextStyle(
            fontFamily: kArabicFont,
            fontWeight: FontWeight.bold,
          ),
          tabs: const [
            Tab(text: 'الأصدقاء', icon: Icon(Icons.people_alt)),
            Tab(text: 'المجموعات', icon: Icon(Icons.group)),
            Tab(text: 'الألعاب', icon: Icon(Icons.videogame_asset)),
          ],
        ),
      ),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0F1B3A8F), cell: 54),
          const IshtarWatermark(),
          TabBarView(
            controller: _tab,
            children: [
              _friendsList(),
              _groupsList(),
              const GamesTab(),
            ],
          ),
          if (_loading && _contacts.isEmpty && _groups.isEmpty)
            const Center(child: CircularProgressIndicator()),
        ],
      ),
      floatingActionButton: _tab.index == 2
          ? null
          : FloatingActionButton(
              onPressed: _tab.index == 0 ? _addFriend : _createGroup,
              backgroundColor: kRoyal,
              child: const Icon(Icons.add, color: Colors.white, size: 30),
            ),
    );
  }

  Widget _groupsList() {
    if (_groups.isEmpty) {
      return _emptyNote('لا توجد مجموعات بعد - اضغط + وأنشئ مجموعة مع أصدقائك');
    }
    return ListView.builder(
      padding: const EdgeInsets.only(top: 8, bottom: 90),
      itemCount: _groups.length,
      itemBuilder: (c, i) {
        final g = _groups[i];
        final id = int.tryParse('${g['id']}') ?? 0;
        final name = (g['name'] ?? 'مجموعة').toString();
        final unread = (g['unread'] ?? 0) as int;
        return PressScale(
          onTap: () async {
            _inChat = true;
            await Navigator.push(
              context,
              iqRoute(
                Screen5Chat(
                  friendName: name,
                  friendNumber: 'G$id',
                  isOnline: true,
                ),
              ),
            );
            _inChat = false;
            _load(silent: true);
          },
          child: GoldCard(
            margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            padding: EdgeInsets.zero,
            child: ListTile(
              leading: Container(
                padding: const EdgeInsets.all(2.2),
                decoration: const BoxDecoration(
                  gradient: kMineGradient,
                  shape: BoxShape.circle,
                ),
                child: const CircleAvatar(
                  backgroundColor: Colors.white24,
                  child: Icon(Icons.group, color: Colors.white),
                ),
              ),
              title: Text(
                name,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: kNight,
                ),
              ),
              subtitle: const Text('مجموعة دردشة'),
              trailing: _unreadBadge(unread),
            ),
          ),
        );
      },
    );
  }
}

// ===================== شاشة المحادثة =====================
class Screen5Chat extends StatefulWidget {
  final String friendName;
  final String friendNumber;
  final bool isOnline;
  final String friendPhoto;

  const Screen5Chat({
    super.key,
    required this.friendName,
    required this.friendNumber,
    this.isOnline = false,
    this.friendPhoto = '',
  });

  @override
  State<Screen5Chat> createState() => _Screen5ChatState();
}

class _Screen5ChatState extends State<Screen5Chat> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  List> _msgs = [];
  Timer? _timer;
  bool _loading = true;
  bool _showStickers = false;

  bool get _isGroup => widget.friendNumber.startsWith('G');
  int get _groupId =>
      int.tryParse(widget.friendNumber.replaceFirst('G', '')) ?? 0;

  @override
  void initState() {
    super.initState();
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

  Future<void> _load() async {
    final me = LocalStore.personalNumber;
    try {
      List rows;
      if (_isGroup) {
        rows = await ApiClient.getRows('messages', {
          'group_id': 'eq.$_groupId',
          'order': 'id.asc',
        });
      } else {
        rows = await ApiClient.getRows('messages', {
          'or':
              '(and(sender_number.eq.$me,receiver_number.eq.${widget.friendNumber}),and(sender_number.eq.${widget.friendNumber},receiver_number.eq.$me))',
          'order': 'id.asc',
        });
        await ApiClient.updateRows(
          'messages',
          {
            'sender_number': 'eq.${widget.friendNumber}',
            'receiver_number': 'eq.$me',
            'is_read': 'eq.false',
          },
          {'is_read': true},
        );
      }

      if (!mounted) return;
      final list = rows.cast>();
      if (_isGroup && list.isNotEmpty) {
        final maxId = int.tryParse('${list.last['id']}') ?? 0;
        if (maxId > 0) await GroupSeen.set(_groupId, maxId);
      }
      setState(() {
        _msgs = list;
        _loading = false;
      });
      _scrollDown();
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _scrollDown() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.animateTo(
          _scroll.position.maxScrollExtent,
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send(String text, {String type = 'text'}) async {
    final body = text.trim();
    if (body.isEmpty) return;
    _ctrl.clear();
    final me = LocalStore.personalNumber;
    try {
      await ApiClient.insertRow('messages', {
        'sender_number': me,
        if (_isGroup)
          'group_id': _groupId
        else
          'receiver_number': widget.friendNumber,
        'content': body,
        'type': type,
        'is_read': false,
      });
      await _load();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إرسال الرسالة')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = LocalStore.personalNumber;
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(
        center: false,
        title: Row(
          children: [
            UserAvatar(photo: widget.friendPhoto, radius: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    widget.friendName,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    _isGroup
                        ? 'مجموعة دردشة'
                        : (widget.isOnline ? 'متصل الآن' : 'غير متصل'),
                    style: const TextStyle(fontSize: 11, color: kGoldLight),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: Stack(
        children: [
          const GeoPattern(color: Color(0x0D1B3A8F), cell: 54),
          const IshtarWatermark(),
          Column(
            children: [
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _msgs.isEmpty
                        ? const Center(
                            child: Text(
                              'ابدأ المحادثة الآن...',
                              style: TextStyle(color: Colors.black54),
                            ),
                          )
                        : ListView.builder(
                            controller: _scroll,
                            padding: const EdgeInsets.all(14),
                            itemCount: _msgs.length,
                            itemBuilder: (_, i) {
                              final m = _msgs[i];
                              final isMe =
                                  (m['sender_number'] ?? '').toString() == me;
                              final content =
                                  (m['content'] ?? m['text'] ?? '').toString();
                              final sticker = findSticker(content);

                              return Align(
                                alignment: isMe
                                    ? Alignment.centerRight
                                    : Alignment.centerLeft,
                                child: Container(
                                  margin:
                                      const EdgeInsets.symmetric(vertical: 5),
                                  padding: sticker != null
                                      ? EdgeInsets.zero
                                      : const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 10,
                                        ),
                                  constraints: BoxConstraints(
                                    maxWidth:
                                        MediaQuery.of(context).size.width *
                                            0.75,
                                  ),
                                  decoration: sticker != null
                                      ? null
                                      : BoxDecoration(
                                          gradient:
                                              isMe ? kHeaderGradient : null,
                                          color: isMe ? null : Colors.white,
                                          borderRadius:
                                              BorderRadius.circular(16),
                                          border: Border.all(
                                            color: isMe
                                                ? kGoldLight
                                                : kGold.withOpacity(0.5),
                                          ),
                                        ),
                                  child: sticker != null
                                      ? SizedBox(
                                          width: 120,
                                          height: 110,
                                          child: stickerCard(sticker),
                                        )
                                      : Text(
                                          content,
                                          style: TextStyle(
                                            color: isMe ? Colors.white : kNight,
                                            fontSize: 15,
                                          ),
                                        ),
                                ),
                              );
                            },
                          ),
              ),
              if (_showStickers)
                StickerPanel(
                  onEmoji: (e) {
                    _ctrl.text = '${_ctrl.text}$e';
                    _ctrl.selection = TextSelection.fromPosition(
                      TextPosition(offset: _ctrl.text.length),
                    );
                  },
                  onSticker: (s) {
                    setState(() => _showStickers = false);
                    _send(s.text, type: 'sticker');
                  },
                ),
              Container(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(top: BorderSide(color: kGold, width: 1.2)),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(
                        _showStickers
                            ? Icons.keyboard
                            : Icons.emoji_emotions_outlined,
                        color: kRoyal,
                      ),
                      onPressed: () =>
                          setState(() => _showStickers = !_showStickers),
                    ),
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        decoration: iqInput('اكتب رسالتك هنا...'),
                        onSubmitted: (_) => _send(_ctrl.text),
                      ),
                    ),
                    const SizedBox(width: 8),
                    PressScale(
                      onTap: () => _send(_ctrl.text),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: const BoxDecoration(
                          gradient: kHeaderGradient,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.send, color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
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

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final t = _ctrl.text.trim();
    if (t.isEmpty) return;
    _ctrl.clear();
    setState(() => LocalStore.notes.insert(0, t));
    await LocalStore.save();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kBeige,
      appBar: iqAppBar(title: const Text('الملاحظات')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    decoration: iqInput('اكتب ملاحظة جديدة...'),
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _add,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kRoyal,
                    foregroundColor: Colors.white,
                  ),
                  child: const Text('حفظ'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Expanded(
              child: LocalStore.notes.isEmpty
                  ? const Center(child: Text('لا توجد ملاحظات محفوظة'))
                  : ListView.builder(
                      itemCount: LocalStore.notes.length,
                      itemBuilder: (_, i) => GoldCard(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          title: Text(LocalStore.notes[i]),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete, color: Colors.red),
                            onPressed: () async {
                              setState(() => LocalStore.notes.removeAt(i));
                              await LocalStore.save();
                            },
                          ),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===================== تبويب الألعاب =====================
class GamesTab extends StatefulWidget {
  const GamesTab({super.key});

  @override
  State<GamesTab> createState() => _GamesTabState();
}

class _GamesTabState extends State<GamesTab> {
  List> _pending = [];
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _checkChallenges();
    _timer =
        Timer.periodic(const Duration(seconds: 5), (_) => _checkChallenges());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _checkChallenges() async {
    try {
      final res = await ApiClient.getRows('game_challenges', {
        'challenged_number': 'eq.${LocalStore.personalNumber}',
        'status': 'eq.pending',
      });
      if (mounted) {
        setState(() => _pending = res.cast>());
      }
    } catch (_) {}
  }

  String _friendNameFor(String number) {
    for (final f in LocalStore.contacts) {
      if ((f['friend_number'] ?? '').toString() == number) {
        return (f['name'] ?? number).toString();
      }
    }
    return number;
  }

  String _gameLabel(String type) {
    switch (type) {
      case 'trivia':
        return 'بنك المعلومات';
      case 'tictactoe':
        return 'X - O';
      case 'word_chain':
        return 'الحبل';
      case 'letter_sort':
        return 'ترتيب الحروف';
      case 'bubble_shooter':
        return 'قاذفة الفقاعات';
      case 'mehibes':
        return 'محيبس';
      default:
        return type;
    }
  }

  Future<void> _challengeFriend(String gameType, String gameName) async {
    if (LocalStore.contacts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف أصدقاء أولاً لتتمكن من تحديهم!')),
      );
      return;
    }
    final friend = await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (c) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        expand: false,
        builder: (_, controller) => Container(
          padding: const EdgeInsets.all(20),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[300],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'اختر صديقاً لتحديه في $gameName',
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView(
                  controller: controller,
                  children: [
                    for (final f in LocalStore.contacts)
                      ListTile(
                        leading: CircleAvatar(
                          backgroundColor: kRoyal,
                          child: Text(
                            ((f['name'] ?? '?').toString().isNotEmpty
                                ? (f['name'] ?? '?').toString()[0]
                                : '?'),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                        title: Text((f['name'] ?? 'صديق').toString()),
                        subtitle: Text((f['friend_number'] ?? '').toString()),
                        onTap: () => Navigator.pop(c, f),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (friend != null) {
      try {
        final challenge = await ApiClient.createChallenge(
          challengerNumber: LocalStore.personalNumber,
          challengedNumber: (friend['friend_number'] ?? '').toString(),
          gameType: gameType,
        );
        if (!mounted || challenge.isEmpty) return;
        _goToGame(
          challenge,
          true,
          (friend['name'] ?? 'صديق').toString(),
        );
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تعذر إرسال التحدي، تحقق من الاتصال')),
          );
        }
      }
    }
  }

  void _goToGame(Map<String, dynamic> c, bool isChallenger, String oppName) {
    final challengeId = c['id'].toString();
    final oppNumber = (isChallenger
            ? c['challenged_number']
            : c['challenger_number'])
        .toString();

    Widget? screen;
    switch (c['game_type']) {
      case 'tictactoe':
        screen = TicTacToeMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'trivia':
        screen = TriviaMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'word_chain':
        screen = WordChainMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'letter_sort':
        screen = LetterSortMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'bubble_shooter':
        screen = BubbleShooterMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
      case 'mehibes':
        screen = MehibesMultiplayer(
          challengeId: challengeId,
          isChallenger: isChallenger,
          opponentNumber: oppNumber,
          opponentName: oppName,
        );
        break;
    }

    if (screen != null) {
      Navigator.push(context, iqRoute(screen));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(15),
      children: [
        if (_pending.isNotEmpty) ...[
          const Text(
            '🔔 تحديات بانتظارك!',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: kRoyal,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          for (final p in _pending)
            Card(
              color: kGoldLight,
              child: ListTile(
                title: Text(
                  'تحدي من ${_friendNameFor((p['challenger_number'] ?? '').toString())}',
                ),
                subtitle:
                    Text('لعبة: ${_gameLabel((p['game_type'] ?? '').toString())}'),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(Icons.check, color: Colors.green),
                      onPressed: () async {
                        final id = p['id'].toString();
                        await ApiClient.acceptChallenge(
                          id,
                          LocalStore.personalNumber,
                        );
                        _checkChallenges();
                        if (!mounted) return;
                        _goToGame(
                          p,
                          false,
                          _friendNameFor(
                            (p['challenger_number'] ?? '').toString(),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.red),
                      onPressed: () async {
                        await ApiClient.declineChallenge(p['id'].toString());
                        _checkChallenges();
                      },
                    ),
                  ],
                ),
              ),
            ),
          const Divider(height: 24),
        ],
        const Text(
          '🎮 الألعاب المتاحة',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: kRoyal,
            fontSize: 16,
          ),
        ),
        const SizedBox(height: 12),
        GridView.count(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          crossAxisCount: 2,
          mainAxisSpacing: 15,
          crossAxisSpacing: 15,
          children: [
            _gameCard(
              '🧠',
              'بنك المعلومات',
              '1000 سؤال متنوع',
              Colors.purple,
              () => _challengeFriend('trivia', 'بنك المعلومات'),
            ),
            _gameCard(
              '❌',
              'X - O',
              'تحدّ صديقك الآن',
              Colors.blue,
              () => _challengeFriend('tictactoe', 'X - O'),
            ),
            _gameCard(
              '🔗',
              'الحبل',
              'كلمات متسلسلة',
              Colors.orange,
              () => _challengeFriend('word_chain', 'الحبل'),
            ),
            _gameCard(
              '🔤',
              'ترتيب الحروف',
              'كوّن الكلمة الصحيحة',
              Colors.teal,
              () => _challengeFriend('letter_sort', 'ترتيب الحروف'),
            ),
            _gameCard(
              '🫧',
              'قاذفة الفقاعات',
              'أعلى نقاط يفوز',
              Colors.pink,
              () => _challengeFriend('bubble_shooter', 'قاذفة الفقاعات'),
            ),
            _gameCard(
              '💍',
              'محيبس',
              'بات لو طاك؟',
              Colors.red,
              () => _challengeFriend('mehibes', 'محيبس'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _gameCard(
    String emoji,
    String title,
    String sub,
    Color color,
    VoidCallback onTap,
  ) {
    return PressScale(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: color.withOpacity(0.88),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: kGoldLight, width: 2),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(0.3),
              blurRadius: 8,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(emoji, style: const TextStyle(fontSize: 42)),
            const SizedBox(height: 6),
            Text(
              title,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 17,
              ),
            ),
            Text(
              sub,
              style: const TextStyle(color: Colors.white70, fontSize: 11),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white24,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'تحدي صديق',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ===================== لعبة محيبس (متعددة اللاعبين) =====================
class MehibesMultiplayer extends MultiplayerGameScreen {
  const MehibesMultiplayer({
    super.key,
    required super.challengeId,
    required super.isChallenger,
    required super.opponentNumber,
    required super.opponentName,
    super.opponentPhoto,
  });

  @override
  State<MehibesMultiplayer> createState() => _MehibesMultiplayerState();
}

class _MehibesMultiplayerState
    extends MultiplayerGameScreenState<MehibesMultiplayer> {
  int _round = 1;
  int? _ringIndex;
  String _hider = '';
  Map<String, int> _scores = {};
  String _winner = '';
  bool _busy = false;

  @override
  void onChallengeUpdated(Map<String, dynamic> data) {
    final raw = data['game_data'];
    final gd = raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};
    final sc = gd['scores'] is Map
        ? Map<String, dynamic>.from(gd['scores'])
        : <String, dynamic>{};

    setState(() {
      _round = (gd['round'] as num?)?.toInt() ?? 1;
      _ringIndex = (gd['ring'] as num?)?.toInt();
      _hider = (gd['hider'] ?? data['challenger_number'] ?? '').toString();
      _scores = {
        LocalStore.personalNumber:
            (sc[LocalStore.personalNumber] as num?)?.toInt() ?? 0,
        widget.opponentNumber:
            (sc[widget.opponentNumber] as num?)?.toInt() ?? 0,
      };
      _winner = (data['winner_number'] ?? '').toString();
    });
  }

  bool get _amHider => _hider == LocalStore.personalNumber;

  Future<void> _hideRing(int hand) async {
    if (_busy || !_amHider || _ringIndex != null || _winner.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      final gd = {
        'round': _round,
        'ring': hand,
        'hider': _hider,
        'scores': _scores,
      };
      await sendMove(
        {'action': 'hide', 'round': _round},
        gd,
        widget.opponentNumber,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _guessHand(int hand) async {
    if (_busy || _amHider || _ringIndex == null || _winner.isNotEmpty) return;
    setState(() => _busy = true);
    try {
      final found = hand == _ringIndex;
      final newScores = Map<String, int>.from(_scores);
      if (found) {
        newScores[LocalStore.personalNumber] =
            (newScores[LocalStore.personalNumber] ?? 0) + 1;
      } else {
        newScores[widget.opponentNumber] =
            (newScores[widget.opponentNumber] ?? 0) + 1;
      }

      if (_round >= 5) {
        final myS = newScores[LocalStore.personalNumber] ?? 0;
        final oppS = newScores[widget.opponentNumber] ?? 0;
        final win = myS > oppS
            ? LocalStore.personalNumber
            : (oppS > myS ? widget.opponentNumber : 'draw');
        await ApiClient.finishChallenge(
          challengeId: widget.challengeId,
          winnerNumber: win,
          finalGameData: {
            'round': _round,
            'ring': null,
            'hider': LocalStore.personalNumber,
            'scores': newScores,
          },
        );
      } else {
        await sendMove(
          {'action': 'guess', 'hand': hand, 'found': found},
          {
            'round': _round + 1,
            'ring': null,
            'hider': LocalStore.personalNumber,
            'scores': newScores,
          },
          LocalStore.personalNumber,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget buildGameContent(
    BuildContext context,
    Map<String, dynamic> challenge,
  ) {
    final myS = _scores[LocalStore.personalNumber] ?? 0;
    final oppS = _scores[widget.opponentNumber] ?? 0;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: kNight,
        appBar: iqAppBar(title: Text('محيبس - الجولة $_round من 5')),
        body: Stack(
          children: [
            const GeoPattern(color: Color(0x14F3D98B)),
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'نقاطك: $myS   |   نقاط ${widget.opponentName}: $oppS',
                    style: const TextStyle(
                      color: kGoldLight,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _amHider
                        ? (_ringIndex == null
                            ? 'اختر اليد التي تخفي فيها المحبس'
                            : 'بانتظار صديقك يكول: طاك لو بات...')
                        : (_ringIndex == null
                            ? 'صديقك يخفي المحبس الآن...'
                            : 'وين المحبس؟ اضغط على اليد!'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 30),
                  GridView.count(
                    shrinkWrap: true,
                    crossAxisCount: 2,
                    mainAxisSpacing: 16,
                    crossAxisSpacing: 16,
                    childAspectRatio: 1.5,
                    children: List.generate(4, (i) {
                      return PressScale(
                        onTap: () => _amHider ? _hideRing(i) : _guessHand(i),
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: kHeaderGradient,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: kGold, width: 2),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Text('✊', style: TextStyle(fontSize: 38)),
                              Text(
                                'يد ${i + 1}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            ),
            if (_winner.isNotEmpty)
              Container(
                color: Colors.black87,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _winner == 'draw'
                            ? 'تعادل!'
                            : (_winner == LocalStore.personalNumber
                                ? 'مبروك الفوز بالمحيبس!'
                                : 'فاز ${widget.opponentName}!'),
                        style: const TextStyle(
                          color: kGold,
                          fontSize: 28,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('العودة للقائمة'),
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
