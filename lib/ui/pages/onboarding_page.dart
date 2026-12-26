import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/api.dart';
import '../../core/models.dart';
import '../../state/app_state.dart';
import '../theme/app_theme.dart';
import '../widgets/brand.dart';
import '../widgets/common.dart';

/// 站点配置表单：首次引导、新增站点、编辑站点共用。
class SiteFormPage extends StatefulWidget {
  const SiteFormPage({super.key, this.existing, this.firstRun = false});

  final Site? existing;
  final bool firstRun;

  @override
  State<SiteFormPage> createState() => _SiteFormPageState();
}

class _SiteFormPageState extends State<SiteFormPage> {
  late final TextEditingController _name =
      TextEditingController(text: widget.existing?.name ?? '');
  late final TextEditingController _url =
      TextEditingController(text: widget.existing?.baseUrl ?? '');
  late final TextEditingController _key =
      TextEditingController(text: widget.existing?.apiKey ?? '');

  final TextEditingController _user = TextEditingController();
  final TextEditingController _pwd = TextEditingController();

  bool _obscure = true;
  bool _obscurePwd = true;
  bool _busy = false;
  String? _error;
  Overview? _probe;
  String _manualMode = 'auto';
  SiteMode? _detectedMode;
  bool _managerTokenAuth = true;
  Timer? _detectTimer;

  bool get _showMode => _url.text.trim().isNotEmpty;

  bool get _managerAuth =>
      _showMode &&
      (_manualMode == SiteMode.manager.value ||
          (_manualMode == 'auto' && _detectedMode == SiteMode.manager));

  /// 域名输入防抖自动探测：仅自动模式且域名看似合法时触发，静默失败。
  void _scheduleAutoDetect() {
    _detectTimer?.cancel();
    _detectTimer = null;
    final url = _url.text.trim();
    final looksLikeDomain = url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.contains('.');
    if (_manualMode != 'auto' || !looksLikeDomain) {
      if (_detectedMode != null) setState(() => _detectedMode = null);
      return;
    }
    _detectTimer = Timer(const Duration(milliseconds: 500), () async {
      if (!mounted) return;
      final current = _url.text.trim();
      if (current != url || _manualMode != 'auto') return;
      try {
        final mode = await ApiClient.detectMode(current);
        if (!mounted) return;
        if (_url.text.trim() != current || _manualMode != 'auto') return;
        if (_detectedMode != mode) setState(() => _detectedMode = mode);
      } catch (_) {
        if (!mounted) return;
        if (_url.text.trim() == current && _detectedMode != null) {
          setState(() => _detectedMode = null);
        }
      }
    });
  }

  @override
  void dispose() {
    _detectTimer?.cancel();
    _name.dispose();
    _url.dispose();
    _key.dispose();
    _user.dispose();
    _pwd.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final url = _url.text.trim();
    if (url.isEmpty) {
      setState(() => _error = '请填写面板域名');
      return;
    }
    FocusScope.of(context).unfocus();
    _detectTimer?.cancel();
    _detectTimer = null;
    // 探测尚未完成时提前识别，保证鉴权区与提交参数一致。
    if (_manualMode == 'auto' && _detectedMode == null) {
      try {
        final mode = await ApiClient.detectMode(url);
        if (!mounted) return;
        setState(() => _detectedMode = mode);
      } catch (_) {
        // 交由 probeSite 做最终识别与报错
      }
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final state = context.read<AppState>();
    try {
      final isCookie = _managerAuth && !_managerTokenAuth;
      final result = await state.probeSite(
        baseUrl: url,
        manualMode: _manualMode == 'auto' ? _detectedMode?.value : _manualMode,
        credential: _managerAuth && !isCookie ? _key.text.trim() : '',
        authType: isCookie ? 'cookie' : 'bearer',
        username: _user.text.trim(),
        password: _pwd.text,
      );
      if (!mounted) return;
      setState(() {
        _probe = result.overview;
        _detectedMode = result.mode;
      });

      final name = _name.text.trim().isEmpty
          ? (Uri.tryParse(normalizeBaseUrl(url))?.host ?? '站点')
          : _name.text.trim();
      final site = widget.existing ?? Site(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: name,
        baseUrl: normalizeBaseUrl(url),
        apiKey: result.credential,
      );
      site
        ..name = name
        ..baseUrl = normalizeBaseUrl(url)
        ..apiKey = result.credential
        ..mode = result.mode.value
        ..authType = result.authType;

      if (widget.existing == null) {
        await state.addSite(site);
      } else {
        await state.updateSite(site);
      }
      if (!mounted) return;
      if (!widget.firstRun && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } on AuthException {
      setState(() => _error = _managerAuth
          ? (_managerTokenAuth
              ? '访问令牌无效，请检查 wbt_ Token'
              : '用户名或密码错误，请重试')
          : '密钥不正确，请检查面板的 api_key');
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } catch (e) {
      setState(() => _error = '连接失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isFirst = widget.firstRun;
    final scheme = theme.colorScheme;

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (isFirst) ...[
          Center(child: const BrandMark(size: 58)),
          const SizedBox(height: 24),
          Center(
            child: Text('连接 WorkBuddy 面板', style: theme.textTheme.headlineMedium),
          ),
          const SizedBox(height: 8),
          Center(
            child: Text(
              '填好域名和访问密钥，就能在手机上查看全站数据',
              style: theme.textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ),
          const SizedBox(height: 30),
        ],
        _label('站点名称', '可选，用于多站切换时区分'),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            hintText: '例如：主力站点',
            prefixIcon: Icon(Icons.dns_outlined, size: 20),
          ),
        ),
        const SizedBox(height: 18),
        _label('面板域名', '支持 https:// 或 http://，可带端口'),
        const SizedBox(height: 8),
        TextField(
          controller: _url,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          decoration: const InputDecoration(
            hintText: 'panel.example.com',
            prefixIcon: Icon(Icons.link_rounded, size: 20),
          ),
          onChanged: (_) {
            setState(() {});
            _scheduleAutoDetect();
          },
        ),
        if (_showMode) ...[
          const SizedBox(height: 18),
          _label('站点模式', '默认自动识别，也可手动指定'),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            value: _manualMode,
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.layers_outlined, size: 20),
            ),
            items: const [
              DropdownMenuItem(value: 'auto', child: Text('自动识别')),
              DropdownMenuItem(
                  value: 'workbuddy2api-panel', child: Text('workbuddy2api-panel')),
              DropdownMenuItem(
                  value: 'workbuddy-manager', child: Text('workbuddy-manager')),
            ],
            onChanged: (v) {
              setState(() {
                _manualMode = v ?? 'auto';
                _detectedMode = null;
                _error = null;
                _probe = null;
              });
              _scheduleAutoDetect();
            },
          ),
        ],
        const SizedBox(height: 18),
        if (_managerAuth) ...[
          _label('鉴权方式', 'manager 的 /api/* 接口不允许空凭据'),
          const SizedBox(height: 8),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: true, label: Text('访问令牌')),
              ButtonSegment(value: false, label: Text('用户名 / 密码')),
            ],
            selected: {_managerTokenAuth},
            onSelectionChanged: (s) => setState(() {
              _managerTokenAuth = s.first;
              _error = null;
            }),
          ),
          const SizedBox(height: 14),
          if (_managerTokenAuth) ...[
            _label('访问令牌（推荐）', '在 manager「设置 → 访问令牌」生成 wbt_ Token'),
            const SizedBox(height: 8),
            TextField(
              controller: _key,
              obscureText: _obscure,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                hintText: 'wbt_...',
                prefixIcon: const Icon(Icons.key_rounded, size: 20),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscure = !_obscure),
                  icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ] else ...[
            _label('用户名', '登录换取会话 Cookie，不落盘密码'),
            const SizedBox(height: 8),
            TextField(
              controller: _user,
              autocorrect: false,
              enableSuggestions: false,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                hintText: 'manager 用户名',
                prefixIcon: Icon(Icons.person_outline_rounded, size: 20),
              ),
            ),
            const SizedBox(height: 12),
            _label('密码', '仅用于换取 wb_session 会话'),
            const SizedBox(height: 8),
            TextField(
              controller: _pwd,
              obscureText: _obscurePwd,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                hintText: '输入密码',
                prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
                suffixIcon: IconButton(
                  onPressed: () => setState(() => _obscurePwd = !_obscurePwd),
                  icon: Icon(_obscurePwd ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
                ),
              ),
              onSubmitted: (_) => _submit(),
            ),
          ],
        ] else ...[
          _label('访问密钥', '即面板配置里的 api_key'),
          const SizedBox(height: 8),
          TextField(
            controller: _key,
            obscureText: _obscure,
            autocorrect: false,
            enableSuggestions: false,
            decoration: InputDecoration(
              hintText: '未开启鉴权可留空',
              prefixIcon: const Icon(Icons.key_rounded, size: 20),
              suffixIcon: IconButton(
                onPressed: () => setState(() => _obscure = !_obscure),
                icon: Icon(_obscure ? Icons.visibility_off_outlined : Icons.visibility_outlined, size: 19),
              ),
            ),
            onSubmitted: (_) => _submit(),
          ),
        ],
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: _error == null
              ? const SizedBox(width: double.infinity)
              : Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(top: 16),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: context.colors.danger.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: context.colors.danger.withOpacity(0.28)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline_rounded, size: 17, color: context.colors.danger),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(color: context.colors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
        ),
        if (_probe != null) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Icon(Icons.check_circle_rounded, size: 16, color: context.colors.success),
              const SizedBox(width: 6),
              Text(
                '已连接${_detectedMode == SiteMode.manager ? ' · ${_detectedMode!.value}' : ''}'
                    ' · v${_probe!.version} · ${_probe!.total} 个账号',
                style: theme.textTheme.bodySmall?.copyWith(color: context.colors.success),
              ),
            ],
          ),
        ],
        const SizedBox(height: 26),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: FilledButton(
            onPressed: _busy ? null : _submit,
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(widget.existing == null ? '连接并进入' : '保存并连接'),
                      const SizedBox(width: 6),
                      const Icon(Icons.arrow_forward_rounded, size: 18),
                    ],
                  ),
          ),
        ),
        if (isFirst) ...[
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.primary.withOpacity(0.06),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: scheme.primary.withOpacity(0.16)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.shield_outlined, size: 18, color: scheme.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '密钥与数据只保存在本机系统 KeyStore，直连你的面板，不经过任何第三方服务器。',
                    style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          Center(
            child: Text('WorkBuddy2API · 原生安卓客户端',
                style: theme.textTheme.labelSmall?.copyWith(letterSpacing: 0.4)),
          ),
        ],
      ],
    );

    if (isFirst) {
      return Scaffold(
        body: Container(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.85),
              radius: 1.1,
              colors: [scheme.primary.withOpacity(0.12), theme.scaffoldBackgroundColor],
            ),
          ),
          child: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 34, 24, 32),
              child: content,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? '添加站点' : '编辑站点'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 4),
              content,
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text, String hint) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 13.5)),
        const SizedBox(width: 8),
        Expanded(child: Text(hint, style: Theme.of(context).textTheme.labelSmall)),
      ],
    );
  }
}

/// 首次启动的引导页。
class OnboardingPage extends StatelessWidget {
  const OnboardingPage({super.key});

  @override
  Widget build(BuildContext context) => const SiteFormPage(firstRun: true);
}

/// 密钥失效时的修复页。
class AuthPage extends StatelessWidget {
  const AuthPage({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return _AuthRepair(site: state.site);
  }
}

class _AuthRepair extends StatelessWidget {
  const _AuthRepair({this.site});
  final Site? site;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isManager = site?.isManager == true;
    final isCookie = isManager && site?.authType == 'cookie';
    final title = isCookie
        ? '会话已过期'
        : (isManager ? '访问令牌已失效' : '密钥已失效');
    final description = isCookie
        ? '站点 ${site?.name ?? ''} 的登录会话已过期，请重新输入用户名密码登录。'
        : (isManager
            ? '站点 ${site?.name ?? ''} 拒绝了当前访问令牌，请更新 wbt_ Token 后继续。'
            : '站点 ${site?.name ?? ''} 拒绝了当前密钥，可能已在面板中修改了 api_key。更新密钥后即可继续。');
    return Scaffold(
      appBar: AppBar(title: const Text('重新验证')),
      body: Padding(
        padding: const EdgeInsets.all(22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.lock_person_outlined, color: context.colors.warning),
                      const SizedBox(width: 8),
                      Text(title, style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(description, style: theme.textTheme.bodySmall),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => SiteFormPage(existing: site)),
              ),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: Text(isCookie ? '重新登录' : '更新密钥'),
            ),
          ],
        ),
      ),
    );
  }
}
