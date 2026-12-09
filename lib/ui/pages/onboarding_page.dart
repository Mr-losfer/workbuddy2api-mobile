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

  bool _obscure = true;
  bool _busy = false;
  String? _error;
  Overview? _probe;

  @override
  void dispose() {
    _name.dispose();
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final url = _url.text.trim();
    if (url.isEmpty) {
      setState(() => _error = '请填写面板域名');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final state = context.read<AppState>();
    try {
      final overview = await state.testSite(url, _key.text);
      if (!mounted) return;
      setState(() => _probe = overview);

      final name = _name.text.trim().isEmpty
          ? (Uri.tryParse(normalizeBaseUrl(url))?.host ?? '站点')
          : _name.text.trim();
      final site = widget.existing ?? Site(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: name,
        baseUrl: normalizeBaseUrl(url),
        apiKey: _key.text.trim(),
      );
      site
        ..name = name
        ..baseUrl = normalizeBaseUrl(url)
        ..apiKey = _key.text.trim();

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
      setState(() => _error = '密钥不正确，请检查面板的 api_key');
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
        ),
        const SizedBox(height: 18),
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
                '已连接 · v${_probe!.version} · ${_probe!.total} 个账号',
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
                      Text('密钥已失效', style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '站点 ${site?.name ?? ''} 拒绝了当前密钥，可能已在面板中修改了 api_key。更新密钥后即可继续。',
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => SiteFormPage(existing: site)),
              ),
              icon: const Icon(Icons.edit_outlined, size: 18),
              label: const Text('更新密钥'),
            ),
          ],
        ),
      ),
    );
  }
}
