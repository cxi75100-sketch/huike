import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/glass/glass_button.dart';
import '../../../core/glass/glass_dialog.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/glass/glass_form.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../../schools/providers/school_providers.dart';
import '../../schools/pages/school_directory_page.dart';
import '../../schools/pages/school_endpoint_page.dart';
import '../../schools/services/school_directory_selection.dart';
import '../../onboarding/pages/onboarding_page.dart';
import '../../schools/services/login_url_policy.dart';
import '../../schools/services/school_repository.dart';
import '../widgets/import_widgets.dart';
import '../../../core/database/database_provider.dart';
import '../services/login_session_coordinator.dart';

/// 导入入口：确认教务地址与风险，之后才创建 WebView。
///
/// 学生不需要知道教务系统类型：执行导入时 App 会依次尝试全部内置
/// 适配器，能识别当前页面的脚本自己会成功。安全准则不变：
/// 候选地址必须显式确认（明文 HTTP 额外警示）；判定与建校/改址共用
/// `checkLoginUrl`（见 knowledge/decisions.md DEC-006）。
class ImportEntryPage extends ConsumerStatefulWidget {
  const ImportEntryPage({super.key});

  @override
  ConsumerState<ImportEntryPage> createState() => _ImportEntryPageState();
}

class _ImportEntryPageState extends ConsumerState<ImportEntryPage> {
  late final TextEditingController _urlController;
  bool _confirmed = false;
  String? _schoolId;
  bool _choosingSchool = false;
  bool _schoolSelected = false;
  final _urlFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final school = ref.read(activeSchoolProvider);
    _schoolId = school?.id;
    _urlController = TextEditingController(text: school?.loginUrl ?? '');
  }

  @override
  void dispose() {
    _urlController.dispose();
    _urlFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    // 异步档案到达或切换学校时才更新；不覆盖当前学校正在编辑的网址。
    ref.listen(activeSchoolProvider, (previous, school) {
      if (school != null && _schoolId != school.id) {
        _schoolId = school.id;
        _urlController.text = school.loginUrl;
        setState(() => _confirmed = false);
      }
    });
    final school = ref.watch(activeSchoolProvider);

    if (school == null) {
      final schools = ref.watch(schoolsProvider);
      final activeId = ref.watch(activeSchoolIdProvider);
      if (schools.hasValue &&
          activeId.hasValue &&
          !schools.hasError &&
          !activeId.hasError &&
          schools.value!.isEmpty) {
        return OnboardingPage(
          forImport: true,
          onSchoolCreated: (_) {
            if (mounted) setState(() => _schoolSelected = true);
          },
        );
      }
      // 读取中 / 读取失败 / 确实还没建校必须区分：三者都渲染成空白页会让
      // 用户以为导入功能坏了，也永远等不到可操作的控件（见 TASK-018A）。
      return Scaffold(
        appBar: AppBar(title: const Text('导入教务课表')),
        body: AmbientBackdrop(child: Center(child: _placeholder(palette))),
      );
    }

    if (canChooseDirectorySchool && !_schoolSelected) {
      return SchoolDirectoryPage(
        onSelected: _applySchoolChoice,
        savedSchoolName: school.displayName,
        onUseSaved: () => setState(() => _schoolSelected = true),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('导入教务课表')),
      body: AmbientBackdrop(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            SectionHeaderLabel('学校'),
            GlassSurface(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      school.displayName,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                  ),
                  if (canChooseDirectorySchool)
                    TextButton(
                      style: TextButton.styleFrom(foregroundColor: palette.ink),
                      onPressed: _choosingSchool ? null : _chooseSchool,
                      child: const Text('选择学校'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SectionHeaderLabel('教务网址'),
            GlassTextField(
              controller: _urlController,
              focusNode: _urlFocus,
              onChanged: (_) => setState(() => _confirmed = false),
              keyboardType: TextInputType.url,
              autofillHints: const [AutofillHints.url],
              decoration: const InputDecoration(
                hintText: 'https://jw.example.edu.cn',
              ),
            ),
            const SizedBox(height: 20),
            RiskConfirmTile(
              confirmed: _confirmed,
              onChanged: (value) => setState(() => _confirmed = value),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        // Scaffold 只让 body 避开键盘，底部栏本身不移动；补上键盘高度，
        // 否则输入网址时 CTA 被键盘盖住（TASK-018A）。
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            16 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: GlassButton(
            onPressed: _confirmed && !_choosingSchool
                ? () => _start(school.id)
                : null,
            label: '确认并进入教务登录',
            icon: Icons.login_rounded,
            size: 48,
            iconColor: palette.accent,
          ),
        ),
      ),
    );
  }

  Future<void> _chooseSchool() async {
    if (_choosingSchool) return;
    setState(() => _choosingSchool = true);
    try {
      final choice = await chooseDirectorySchool(context);
      if (!mounted || choice == null) return;
      await _applySchoolChoice(choice);
    } finally {
      if (mounted) setState(() => _choosingSchool = false);
    }
  }

  Future<void> _applySchoolChoice(SchoolDirectoryChoice choice) async {
    setState(() => _choosingSchool = true);
    try {
      final entry = choice.entry;
      if (entry == null) {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (formContext) => OnboardingPage(
              forImport: true,
              startWithSearch: false,
              onSchoolCreated: (_) {
                setState(() => _schoolSelected = true);
                Navigator.of(formContext).pop();
              },
            ),
          ),
        );
        return;
      }
      final selection = ref.read(schoolDirectorySelectionProvider);
      final existing = await selection.findExisting(entry);
      if (!mounted) return;
      if (existing != null) {
        // Keep the current unsaved form for a reselected school. A conflicting
        // public URL requires a choice before changing active school/binding.
        final currentUrl = _schoolId == existing.id
            ? _urlController.text
            : existing.loginUrl;
        var chosenUrl = currentUrl;
        if (choice.endpoint != null) {
          final result = await confirmSchoolEndpointUrl(
            context,
            savedUrl: currentUrl,
            selectedUrl: choice.endpoint!.url,
          );
          if (!mounted || result == null) return;
          chosenUrl = result;
        }
        await ref.read(databaseProvider).transaction(() async {
          await selection.bind(existing.id, entry);
          await ref.read(schoolRepositoryProvider).setActiveSchool(existing.id);
        });
        if (!mounted) return;
        setState(() {
          _schoolId = existing.id;
          _schoolSelected = true;
          _urlController.text = chosenUrl;
          _confirmed = false;
        });
      } else {
        await Navigator.of(context).push<void>(
          MaterialPageRoute(
            builder: (formContext) => OnboardingPage(
              forImport: true,
              initialDirectoryEntry: entry,
              initialEndpoint: choice.endpoint,
              onSchoolCreated: (_) {
                setState(() => _schoolSelected = true);
                Navigator.of(formContext).pop();
              },
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('暂时无法选择学校，请重试。')));
      }
    } finally {
      if (mounted) setState(() => _choosingSchool = false);
    }
  }

  /// 没有可导入的学校时的占位：加载中、读取失败、未建校各有各的说法。
  Widget _placeholder(AppPalette palette) {
    final schools = ref.watch(schoolsProvider);
    final activeId = ref.watch(activeSchoolIdProvider);

    if ((schools.isLoading && !schools.hasValue) ||
        (activeId.isLoading && !activeId.hasValue)) {
      return Column(
        key: const ValueKey('import-loading'),
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.4),
          ),
          const SizedBox(height: 14),
          Text(
            '正在读取学校信息…',
            style: TextStyle(fontSize: 14, color: palette.inkSecondary),
          ),
        ],
      );
    }

    if (schools.hasError || activeId.hasError) {
      return Column(
        key: const ValueKey('import-error'),
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded, size: 26, color: palette.danger),
          const SizedBox(height: 12),
          Text(
            '读不到学校信息，请重试。',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: palette.inkSecondary),
          ),
          const SizedBox(height: 16),
          GlassButton(
            onPressed: () {
              ref.invalidate(schoolsProvider);
              ref.invalidate(activeSchoolIdProvider);
            },
            label: '重试',
            icon: Icons.refresh_rounded,
            size: 44,
            iconColor: palette.accent,
          ),
        ],
      );
    }

    return const OnboardingPage(forImport: true);
  }

  Future<void> _start(String schoolId) async {
    final messenger = ScaffoldMessenger.of(context);
    // 明文 HTTP 不按学校名单拦截（站点协议由学校决定），判定与建校/改址共用同一函数。
    final check = checkLoginUrl(_urlController.text, required: true);
    if (!check.ok) {
      messenger.showSnackBar(SnackBar(content: Text(check.error!)));
      return;
    }
    final uri = check.uri!;

    final ok = await showGlassDialog<bool>(
      context: context,
      builder: (dialogContext) => GlassDialog(
        title: const Text('进入教务登录页'),
        content: Text(
          '即将打开 ${uri.host}。账号与密码只在该学校的官方页面输入，'
          '本应用不接触登录凭据；导入结果会先预览、经确认后才写入。'
          '${uri.scheme == 'http' ? '\n\n注意：该站点为明文 HTTP，'
                    '请确认地址属于你学校。' : ''}',
        ),
        actions: [
          GlassDialogAction(
            label: '取消',
            onPressed: () => Navigator.pop(dialogContext, false),
          ),
          GlassDialogAction(
            label: '继续',
            primary: true,
            onPressed: () => Navigator.pop(dialogContext, true),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;

    final target = await captureImportTarget(
      ref.read(databaseProvider),
      schoolId,
    );
    if (!mounted) return;
    final repository = ref.read(schoolRepositoryProvider);
    await repository.updateLoginUrl(schoolId, uri);
    if (!mounted) return;
    context.push(
      '/import/web?host=${Uri.encodeComponent(uri.host)}'
      '&url=${Uri.encodeComponent(uri.toString())}'
      '&school=${Uri.encodeComponent(schoolId)}',
      extra: target,
    );
  }
}
