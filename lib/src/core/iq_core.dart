import 'dart:convert';
import 'dart:math';

/// منطق نقي صغير قابل للاختبار، مستخرج من الملف الرئيسي تدريجياً.
/// لا يعتمد على Flutter أو الشبكة أو التخزين.

String iqNormalizeSearch(String input) {
  var s = input.trim().toLowerCase();
  const arabicDigits = '٠١٢٣٤٥٦٧٨٩';
  const easternDigits = '۰۱۲۳۴۵۶۷۸۹';
  for (var i = 0; i < 10; i++) {
    s = s.replaceAll(arabicDigits[i], '$i').replaceAll(easternDigits[i], '$i');
  }
  s = s
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll('إ', 'ا')
      .replaceAll('أ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي')
      .replaceAll(RegExp(r'\s+'), ' ');
  return s;
}

bool iqMatchesSearch(String haystack, String query) {
  final q = iqNormalizeSearch(query);
  if (q.isEmpty) return true;
  return iqNormalizeSearch(haystack).contains(q);
}

String iqCleanDisplayText(String input, {int maxLength = 80}) {
  var s = input
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F\u202A-\u202E\u2066-\u2069]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (s.length > maxLength) s = s.substring(0, maxLength).trim();
  return s;
}

// الرقم الشخصي: 12 خانة تبدأ بـ 0720. نقبل مؤقتاً صيغة 9 خانات القديمة حتى تكتمل عملية التحويل على السيرفر
bool iqIsPersonalNumber(String value) =>
    RegExp(r'^(0720\d{8}|\d{9})$').hasMatch(value.trim());

// الصيغة الجديدة فقط (تستخدم لحقول الادخال والدخول)
bool iqIsNewPersonalNumber(String value) =>
    RegExp(r'^0720\d{8}$').hasMatch(value.trim());

bool iqIsStrongPassword(String password) {
  if (password.length < 8 || password.length > 128) return false;
  return password.contains(RegExp(r'[A-Z]')) &&
      password.contains(RegExp(r'[0-9]')) &&
      password.contains(RegExp(r'[^A-Za-z0-9]'));
}

String iqSecureId([Random? random]) {
  final r = random ?? Random.secure();
  final bytes = List<int>.generate(16, (_) => r.nextInt(256));
  return base64UrlEncode(bytes).replaceAll('=', '');
}

enum IqSessionCheck { valid, invalid, unknown }

IqSessionCheck iqClassifyRenewResult(Object? result) {
  if (result == true) return IqSessionCheck.valid;
  if (result == false || result == null) return IqSessionCheck.invalid;
  if (result is Map) {
    if (result['ok'] == true) return IqSessionCheck.valid;
    if (result['ok'] == false) return IqSessionCheck.invalid;
    final token = result['token'];
    if (token is String && token.isNotEmpty) return IqSessionCheck.valid;
    return IqSessionCheck.unknown;
  }
  if (result is String) {
    final v = result.trim().toLowerCase();
    if (v.isEmpty || v == 'false' || v == 'null') {
      return IqSessionCheck.invalid;
    }
    if (v == 'true' || v == 'ok') return IqSessionCheck.valid;
  }
  return IqSessionCheck.unknown;
}

bool iqIsExplicitSessionError(String code, int? statusCode) {
  if (statusCode == 401 || statusCode == 403) return true;
  final c = code.toLowerCase();
  return c.contains('invalid_session') ||
      c.contains('session_expired') ||
      c.contains('not_logged_in') ||
      c.contains('unauthorized') ||
      c.contains('invalid_token');
}

class IqSnakesTransition {
  final int from;
  final int dice;
  final int landed;
  final int to;
  final String event;

  const IqSnakesTransition({
    required this.from,
    required this.dice,
    required this.landed,
    required this.to,
    required this.event,
  });
}

const Map<int, int> iqSnakesLadders = {
  4: 25,
  13: 46,
  33: 49,
  42: 63,
  50: 69,
  62: 81,
  74: 92,
};

const Map<int, int> iqSnakesSnakes = {
  27: 5,
  40: 3,
  43: 18,
  54: 31,
  66: 45,
  76: 58,
  89: 53,
  99: 41,
};

IqSnakesTransition iqSnakesTransition(int from, int dice) {
  if (from < 1 || from > 100) {
    throw ArgumentError.value(from, 'from', 'must be between 1 and 100');
  }
  if (dice < 1 || dice > 6) {
    throw ArgumentError.value(dice, 'dice', 'must be between 1 and 6');
  }
  if (from + dice > 100) {
    return IqSnakesTransition(
      from: from,
      dice: dice,
      landed: from,
      to: from,
      event: 'overshoot',
    );
  }
  final landed = from + dice;
  var to = landed;
  var event = 'none';
  for (var i = 0; i < 8; i++) {
    final ladder = iqSnakesLadders[to];
    if (ladder != null) {
      to = ladder;
      event = 'ladder';
      continue;
    }
    final snake = iqSnakesSnakes[to];
    if (snake != null) {
      to = snake;
      event = 'snake';
      continue;
    }
    break;
  }
  if (to == 100) event = 'win';
  return IqSnakesTransition(
    from: from,
    dice: dice,
    landed: landed,
    to: to,
    event: event,
  );
}

String iqBaghdadDay(DateTime utcNow) {
  final baghdad = utcNow.toUtc().add(const Duration(hours: 3));
  final y = baghdad.year.toString().padLeft(4, '0');
  final m = baghdad.month.toString().padLeft(2, '0');
  final d = baghdad.day.toString().padLeft(2, '0');
  return '$y-$m-$d';
}
