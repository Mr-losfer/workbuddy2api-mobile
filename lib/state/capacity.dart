import 'dart:math' as math;

import '../core/format.dart';
import '../core/models.dart';

/// 单个模型的全站「预计可产出 token」估算。
///
/// 口径：账号剩余积分 ÷ 该模型实测每千 token 单价 × 1000，逐号累加。
/// - 单价取账号自己的 model_costs（真实请求测出来的），没有样本的号用全站中位数补；
/// - 完全没有单价样本时不做臆测，estimate 返回 null，界面显示「等待样本」；
/// - 企业号 credits_total = -1 视为不限量，单独标注。
class CapacityEstimate {
  final String modelId;
  final double? tokens;
  final double usedTokens;
  final double? credits;
  final double? costPer1k;

  /// 每百万 token 平均积分单价（manager 模式按今日均价折算）。
  final double? creditsPer1m;
  final int accounts;
  final int samples;
  final int unlimitedAccounts;
  final double todayUsedTokens;
  final double? daysLeft;

  const CapacityEstimate({
    required this.modelId,
    this.tokens,
    this.usedTokens = 0,
    this.credits,
    this.costPer1k,
    this.creditsPer1m,
    this.accounts = 0,
    this.samples = 0,
    this.unlimitedAccounts = 0,
    this.todayUsedTokens = 0,
    this.daysLeft,
  });

  bool get hasData => tokens != null && tokens! > 0;

  double? get usedPercent {
    if (!hasData) return null;
    return (usedTokens / tokens! * 100).clamp(0, 100);
  }

  static CapacityEstimate compute({
    required Overview overview,
    required UsageData today,
    required String modelId,
  }) {
    final bare = modelId.contains(':') ? modelId.split(':').last : modelId;

    // 今日该模型已用
    var used = 0.0;
    for (final row in today.byModel) {
      final key = row.key.contains(':') ? row.key.split(':').last : row.key;
      if (key == bare || row.key == modelId) {
        used += row.totalTokens.toDouble();
      }
    }

    final costs = <String, double>{};
    final credits = <String, double>{};
    var unlimited = 0;
    var samples = 0;

    for (final a in overview.accounts) {
      if (a.disabled) continue;
      final c = a.credits;
      if (c != null && c > 0) credits[a.uid] = c;
      if (a.creditsTotal != null && a.creditsTotal! < 0) unlimited++;
      for (final mc in a.modelCosts) {
        final m = mc.model.contains(':') ? mc.model.split(':').last : mc.model;
        if (m == bare && mc.costPer1k > 0) {
          costs[a.uid] = mc.costPer1k;
          samples++;
          break;
        }
      }
    }

    if (credits.isEmpty) {
      return CapacityEstimate(
        modelId: modelId,
        usedTokens: used,
        todayUsedTokens: used,
        unlimitedAccounts: unlimited,
      );
    }

    double? median;
    if (costs.isNotEmpty) {
      final sorted = costs.values.toList()..sort();
      final mid = sorted.length ~/ 2;
      median = sorted.length.isOdd
          ? sorted[mid]
          : (sorted[mid - 1] + sorted[mid]) / 2;
    }

    var totalTokens = 0.0;
    var totalCredits = 0.0;
    var counted = 0;
    credits.forEach((uid, credit) {
      final cost = costs[uid] ?? median;
      if (cost == null || cost <= 0) return;
      totalTokens += credit / cost * 1000;
      totalCredits += credit;
      counted++;
    });

    if (median == null || counted == 0) {
      return CapacityEstimate(
        modelId: modelId,
        usedTokens: used,
        credits: totalCredits,
        accounts: counted,
        unlimitedAccounts: unlimited,
        todayUsedTokens: used,
      );
    }

    final daysLeft = used > 0 ? totalTokens / used : null;
    return CapacityEstimate(
      modelId: modelId,
      tokens: totalTokens,
      usedTokens: used,
      credits: totalCredits,
      costPer1k: median,
      accounts: counted,
      samples: samples,
      unlimitedAccounts: unlimited,
      todayUsedTokens: used,
      daysLeft: daysLeft,
    );
  }

  /// manager 口径：上游没有 `model_costs`，按今日平均积分单价折算全站可用量与可撑天数。
  ///
  /// `均价 = todayCredit / todayTokens * 1e6`（积分/1M token），
  /// `estTokens = totalCredits / 均价 * 1e6`，`daysLeft = totalCredits / todayCredit`。
  /// 今日无扣费时不臆测，返回空估算（界面显示「—」）。
  static CapacityEstimate fromDailyAverage({
    required Overview overview,
    required UsageData today,
  }) {
    final totalCredits = overview.totalCredits;
    final todayTokens = today.totals.totalTokens.toDouble();
    final todayCredit =
        workbuddyCredits(today.totals.creditUnits) ?? today.totals.credits;
    final creditsPer1m =
        todayTokens > 0 && todayCredit > 0 ? todayCredit / todayTokens * 1e6 : null;
    final tokens = creditsPer1m != null && creditsPer1m > 0
        ? totalCredits / creditsPer1m * 1e6
        : null;
    final daysLeft = todayCredit > 0 ? totalCredits / todayCredit : null;
    final counted = overview.accounts
        .where((a) => !a.disabled && (a.credits ?? 0) > 0)
        .length;
    return CapacityEstimate(
      modelId: '',
      tokens: tokens,
      usedTokens: todayTokens,
      credits: totalCredits,
      creditsPer1m: creditsPer1m,
      accounts: counted,
      todayUsedTokens: todayTokens,
      daysLeft: daysLeft,
    );
  }

  /// 选择默认模型：今天消耗最多的；没有用量就挑单价样本最多的。
  static String pickDefaultModel(UsageData today, Overview overview, List<String> available) {
    if (today.byModel.isNotEmpty) {
      final sorted = [...today.byModel]..sort((a, b) => b.totalTokens.compareTo(a.totalTokens));
      final key = sorted.first.key;
      final bare = key.contains(':') ? key.split(':').last : key;
      if (bare.isNotEmpty) return bare;
    }
    final counts = <String, int>{};
    for (final a in overview.accounts) {
      for (final mc in a.modelCosts) {
        final m = mc.model.contains(':') ? mc.model.split(':').last : mc.model;
        counts[m] = (counts[m] ?? 0) + 1;
      }
    }
    if (counts.isNotEmpty) {
      final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
      return best.key;
    }
    if (available.isNotEmpty) return available.first;
    return '';
  }

  /// 展示用：把 token 数换算成「x 亿」的量级说明。
  static String magnitude(double? tokens) {
    if (tokens == null) return '—';
    if (tokens >= 1e8) return '${(tokens / 1e8).toStringAsFixed(2)} 亿';
    if (tokens >= 1e4) return '${(tokens / 1e4).toStringAsFixed(1)} 万';
    return tokens.toStringAsFixed(0);
  }
}

double medianOf(Iterable<double> values) {
  final list = values.toList()..sort();
  if (list.isEmpty) return 0;
  final mid = list.length ~/ 2;
  return list.length.isOdd ? list[mid] : (list[mid - 1] + list[mid]) / 2;
}

/// 7 日平均日消耗（用于「预计可撑天数」的稳健口径）。
double averageDailyTokens(UsageData week) {
  if (week.series.isEmpty) return 0;
  var total = 0;
  for (final p in week.series) {
    total += p.totalTokens;
  }
  final days = math.max(1, week.series.length / 24);
  return total / days;
}
