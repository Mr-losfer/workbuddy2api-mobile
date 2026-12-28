import 'package:intl/intl.dart';

import 'models.dart';

/// 全站统一的数字 / 时间展示口径。
class Fmt {
  Fmt._();

  static final NumberFormat _int = NumberFormat.decimalPattern('zh_CN');
  static final DateFormat _hm = DateFormat('HH:mm');
  static final DateFormat _mdhm = DateFormat('MM-dd HH:mm');
  static final DateFormat _ymd = DateFormat('yyyy-MM-dd');

  /// token 数：1.23亿 / 4567.8万 / 12.3k / 987
  static String tokens(num? v) {
    if (v == null) return '—';
    final n = v.toDouble();
    if (n.isNaN || n.isInfinite) return '—';
    if (n.abs() >= 1e8) return '${_trim(n / 1e8, 2)}亿';
    if (n.abs() >= 1e4) return '${_trim(n / 1e4, 1)}万';
    if (n.abs() >= 1e3) return '${_trim(n / 1e3, 1)}k';
    return _int.format(n.round());
  }

  static String _trim(double v, int digits) {
    var s = v.toStringAsFixed(digits);
    if (s.contains('.')) {
      s = s.replaceFirst(RegExp(r'0+$'), '');
      s = s.replaceFirst(RegExp(r'\.$'), '');
    }
    return s;
  }

  static String count(num? v) => v == null ? '—' : _int.format(v.round());

  static String credit(num? v) {
    if (v == null) return '—';
    final d = v.toDouble();
    if (d == d.roundToDouble() && d.abs() < 1e9) return _int.format(d.round());
    return _trim(d, 2);
  }

  static String pct(num? v, {int digits = 1}) {
    if (v == null) return '—';
    return '${v.toStringAsFixed(digits)}%';
  }

  static String ms(num? v) {
    if (v == null) return '—';
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(2)}s';
    return '${v.round()}ms';
  }

  static String uptime(int seconds) {
    final d = Duration(seconds: seconds);
    if (d.inDays > 0) return '${d.inDays}天${d.inHours % 24}小时';
    if (d.inHours > 0) return '${d.inHours}小时${d.inMinutes % 60}分';
    return '${d.inMinutes}分钟';
  }

  static DateTime? parseTime(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final s = raw.trim();
    // 上游 manager 的 ts 是 Unix 秒整数（10 位）或毫秒整数（11~13 位），
    // 也可能以纯数字字符串透传；统一按本地时间解析，避免回退成「—」。
    if (RegExp(r'^\d{10,13}$').hasMatch(s)) {
      final epoch = int.parse(s);
      final t = s.length <= 10
          ? DateTime.fromMillisecondsSinceEpoch(epoch * 1000)
          : DateTime.fromMillisecondsSinceEpoch(epoch);
      return t.year <= 1 ? null : t.toLocal();
    }
    final t = DateTime.tryParse(s);
    if (t == null) return null;
    // Go 的零值时间当作「无」
    if (t.year <= 1) return null;
    return t.toLocal();
  }

  static String time(String? raw) {
    final t = parseTime(raw);
    if (t == null) return '—';
    final now = DateTime.now();
    if (t.year == now.year && t.month == now.month && t.day == now.day) {
      return _hm.format(t);
    }
    if (t.year == now.year) return _mdhm.format(t);
    return _ymd.format(t);
  }

  static String dateTime(String? raw) {
    final t = parseTime(raw);
    return t == null ? '—' : _mdhm.format(t);
  }

  static String ago(String? raw) {
    final t = parseTime(raw);
    if (t == null) return '—';
    final diff = DateTime.now().difference(t);
    if (diff.inSeconds < 60) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
    if (diff.inHours < 24) return '${diff.inHours} 小时前';
    if (diff.inDays < 30) return '${diff.inDays} 天前';
    return _ymd.format(t);
  }

  static String day(DateTime d) => _ymd.format(d);
}

/// 积分消耗摘要：不同平台的积分计费单位不可相加，多平台时逐项列出。
/// 单平台 WorkBuddy 显示「523.4 积分」，其他平台显示「36.8 TraeWork 国内积分」。
String creditSummary(List<CreditUsage> units, {String empty = '—', bool short = false}) {
  if (units.isEmpty) return empty;
  if (units.length == 1) {
    final u = units.first;
    if (short) return Fmt.credit(u.credits);
    if (u.unitKey == 'workbuddy:credits') return '${Fmt.credit(u.credits)} 积分';
    return '${Fmt.credit(u.credits)} ${u.unitLabel.replaceAll(' ', '\u00A0')}';
  }
  // 平台与数值之间用不换行空格，避免折行时把平台名和金额拆开。
  return units
      .map((u) => '${u.unitPlatform.replaceAll(' ', '\u00A0')}\u00A0${Fmt.credit(u.credits)}')
      .join(' · ');
}

/// WorkBuddy 积分消耗（与总览「剩余积分」同口径），无扣费样本时返回 null。
double? workbuddyCredits(List<CreditUsage> units) {
  for (final u in units) {
    if (u.unitKey == 'workbuddy:credits') return u.credits;
  }
  return null;
}

/// 平台账号历史累计消耗（providers 接口 usage，按单位分组）。无已知扣费样本返回 [empty]。
String providerChargeSummary(List<ProviderUsage> rows, {String empty = '—'}) {
  final byUnit = <String, double>{};
  var known = 0;
  for (final r in rows) {
    if (r.chargeKnown <= 0) continue;
    final unit = r.unit.isEmpty ? '积分' : r.unit;
    byUnit[unit] = (byUnit[unit] ?? 0) + r.charge;
    known += r.chargeKnown;
  }
  if (known == 0) return empty;
  return byUnit.entries.map((e) => '${Fmt.credit(e.value)} ${e.key}').join(' · ');
}
