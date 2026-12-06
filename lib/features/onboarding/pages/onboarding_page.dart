import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_palette.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/glass/glass_surface.dart';
import '../../../core/glass/glass_button.dart';
import '../../../core/glass/glass_form.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../../../core/database/database_provider.dart';
import '../../schools/models/school_directory_entry.dart';
import '../../schools/models/school_endpoint_entry.dart';
import '../../schools/pages/school_endpoint_page.dart';
import '../../schools/pages/school_directory_page.dart';
import '../../schools/services/school_directory_selection.dart';
import '../../schools/services/school_endpoint_directory.dart';
import '../../schools/services/login_url_policy.dart';
import '../../schools/services/school_presets.dart';
import '../../schools/services/school_repository.dart';
import '../../import/widgets/import_widgets.dart';

/// 创建学校 + 第一学期。
///
/// 学生不需要知道学校用什么教务系统：教务网址选填，适配器在导入时
/// 由 App 依次自动尝试。没有「默认学校」：主动导入时才建立档案。
/// 开学周一必须由用户按校历给出，App 不猜测日期。
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({
    super.key,
    this.forImport = false,
    this.initialDirectoryEntry,
    this.initialEndpoint,
    this.onSchoolCreated,
    this.startWithSearch = true,
  });

  final bool forImport;
  final SchoolDirectoryEntry? initialDirectoryEntry;
  final SchoolEndpointEntry? initialEndpoint;
  final ValueChanged<String>? onSchoolCreated;
  final bool startWithSearch;

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _nameController = TextEditingController();
  final _urlController = TextEditingController();
  DateTime _firstWeekMonday = _defaultMonday();
  int _totalWeeks = 20;
  bool _creating = false;
  bool _choosingSchool = false;
  late bool _showSearch;
  SchoolEndpointEntry? _endpoint;
  SchoolDirectoryEntry? _directoryEntry;
  final _urlFocus = FocusNode();
  final _nameFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    _showSearch =
        widget.startWithSearch && widget.initialDirectoryEntry == null;
    _directoryEntry = widget.initialDirectoryEntry;
    _nameController.text = _directoryEntry?.name ?? '';
    if (widget.initialEndpoint?.directoryId == _directoryEntry?.id) {
      _endpoint = widget.initialEndpoint;
      _urlController.text = _endpoint?.url ?? '';
    }
  }

  static DateTime _defaultMonday() {
    final now = DateTime.now();
    final weekday = now.weekday;
    final monday = now.subtract(Duration(days: weekday - 1));
    return DateTime(monday.year, monday.month, monday.day);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    _urlFocus.dispose();
    _nameFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_showSearch && canChooseDirectorySchool) {
      return SchoolDirectoryPage(onSelected: _applySchoolChoice);
    }
    final palette = AppTheme.paletteOf(context);
    final selectedEndpoint = _directoryEntry != null && _endpoint != null;
    final hasRecommendedEndpoint =
        _directoryEntry != null &&
        (ref
                .watch(schoolEndpointDirectoryProvider)
                .asData
                ?.value
                .recommendedFor(_directoryEntry!.id)
                .isNotEmpty ??
            false);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          selectedEndpoint
              ? '设置学期'
              : widget.forImport
              ? '准备导入课表'
              : '添加学校',
        ),
      ),
      body: AmbientBackdrop(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            if (selectedEndpoint)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(_directoryEntry!.name),
                subtitle: Text(_endpoint!.url),
                trailing: TextButton(
                  onPressed: _creating ? null : _chooseSchool,
                  child: const Text('更换'),
                ),
              ),
            if (!selectedEndpoint) ...[
              if (canChooseDirectorySchool && widget.startWithSearch)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: palette.ink),
                    onPressed: _creating || _choosingSchool
                        ? null
                        : _chooseSchool,
                    icon: const Icon(Icons.search_rounded),
                    label: const Text('选择学校'),
                  ),
                ),
              GlassTextField(
                controller: _nameController,
                focusNode: _nameFocus,
                onChanged: (name) {
                  if (_directoryEntry != null &&
                      name.trim() != _directoryEntry!.name) {
                    setState(() {
                      _directoryEntry = null;
                      if (_endpoint != null) _urlController.clear();
                      _endpoint = null;
                    });
                  }
                },
                decoration: const InputDecoration(
                  labelText: '学校名称（必填）',
                  hintText: '如：某某大学',
                ),
              ),
              const SizedBox(height: 14),
              if (_directoryEntry != null && _endpoint == null) ...[
                Text(
                  hasRecommendedEndpoint
                      ? '你仍可手动输入学校教务系统网址。'
                      : missingSchoolEndpointMessage,
                  style: TextStyle(color: palette.inkSecondary),
                ),
                const SizedBox(height: 8),
              ],
              GlassTextField(
                controller: _urlController,
                focusNode: _urlFocus,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: '教务网址（选填）',
                  hintText: 'https://jw.example.edu.cn',
                ),
              ),
            ],
            const SizedBox(height: 20),
            SectionHeaderLabel('学期'),
            _dateTile(palette),
            const SizedBox(height: 12),
            Row(
              children: [
                Text(
                  '教学周数',
                  style: TextStyle(fontSize: 14.5, color: palette.ink),
                ),
                const Spacer(),
                GlassButton.icon(
                  icon: Icons.remove,
                  tooltip: '减少教学周数',
                  semanticLabel: '减少教学周数',
                  onPressed: _totalWeeks > 1
                      ? () => setState(() => _totalWeeks -= 1)
                      : null,
                  size: 36,
                ),
                Text(
                  '$_totalWeeks',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: palette.ink,
                  ),
                ),
                GlassButton.icon(
                  icon: Icons.add,
                  tooltip: '增加教学周数',
                  semanticLabel: '增加教学周数',
                  onPressed: _totalWeeks < 30
                      ? () => setState(() => _totalWeeks += 1)
                      : null,
                  size: 36,
                ),
              ],
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            8,
            20,
            16 +
                (canChooseDirectorySchool
                    ? MediaQuery.viewInsetsOf(context).bottom
                    : 0),
          ),
          child: GlassButton(
            onPressed: _creating || _choosingSchool ? null : _create,
            label: _creating
                ? '正在准备'
                : selectedEndpoint
                ? '继续'
                : '创建学校',
            size: 52,
            intensity: GlassIntensity.prominent,
            tint: palette.accent,
          ),
        ),
      ),
    );
  }

  Widget _dateTile(AppPalette palette) => GlassSurface(
    interactive: true,
    onTap: _pickDate,
    radius: 16,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    child: SizedBox(
      child: Row(
        children: [
          // 窄屏 + 大字体时让标签先省略，别把日期挤出去。
          Expanded(
            child: Text(
              '开学第一周周一',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 14.5, color: palette.inkSecondary),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            DateFormat('yyyy-MM-dd').format(_firstWeekMonday),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              fontFeatures: const [FontFeature.tabularFigures()],
              color: palette.accent,
            ),
          ),
          const SizedBox(width: 6),
          Icon(Icons.chevron_right, size: 20, color: palette.inkTertiary),
        ],
      ),
    ),
  );

  Future<void> _chooseSchool() async {
    if (_choosingSchool || _creating) return;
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
    if (!mounted || _creating) return;
    if (choice.entry == null) {
      setState(() {
        _showSearch = false;
        _directoryEntry = null;
        if (_endpoint != null) {
          _nameController.clear();
          _urlController.clear();
        }
        _endpoint = null;
      });
      _nameFocus.requestFocus();
      return;
    }
    final sameSchool = _directoryEntry?.id == choice.entry!.id;
    String? url = sameSchool ? _urlController.text : '';
    if (choice.endpoint != null) {
      url = await confirmSchoolEndpointUrl(
        context,
        savedUrl: sameSchool ? _urlController.text : '',
        selectedUrl: choice.endpoint!.url,
      );
      if (!mounted || url == null) return;
    }
    setState(() {
      _showSearch = false;
      _directoryEntry = choice.entry;
      _nameController.text = choice.entry!.name;
      _urlController.text = url!;
      _endpoint = choice.endpoint?.url == url ? choice.endpoint : null;
    });
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _firstWeekMonday,
      firstDate: DateTime(2020),
      lastDate: DateTime(2040),
    );
    if (picked != null) {
      setState(
        () =>
            _firstWeekMonday = DateTime(picked.year, picked.month, picked.day),
      );
    }
  }

  Future<void> _create() async {
    final messenger = ScaffoldMessenger.of(context);
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      messenger.showSnackBar(const SnackBar(content: Text('学校名称不能为空')));
      return;
    }
    var loginUrl = '';
    var hosts = <String>[];
    // 明文 HTTP 与 HTTPS 都接受（校方决定协议），判定与其它入口共用同一函数。
    final check = checkLoginUrl(_urlController.text);
    if (!check.ok) {
      messenger.showSnackBar(SnackBar(content: Text(check.error!)));
      return;
    }
    if (check.uri != null) {
      loginUrl = check.uri!.toString();
      hosts = [check.uri!.host];
    }

    setState(() => _creating = true);
    try {
      final repository = ref.read(schoolRepositoryProvider);
      final schoolId = await ref.read(databaseProvider).transaction(() async {
        final school = await repository.createSchool(
          displayName: name,
          adapterId: loginUrl.isEmpty ? '' : 'auto',
          loginUrl: loginUrl,
          confirmedHosts: hosts,
          presetId: presetByDisplayName(name)?.id ?? '',
        );
        await repository.createSemester(
          schoolId: school.id,
          firstWeekMonday: _firstWeekMonday,
          totalWeeks: _totalWeeks,
        );
        final directoryEntry = _directoryEntry;
        if (directoryEntry != null && directoryEntry.name == name) {
          await ref
              .read(schoolDirectorySelectionProvider)
              .bind(school.id, directoryEntry);
        }
        await repository.setActiveSchool(school.id);
        return school.id;
      });
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        messenger.showSnackBar(SnackBar(content: Text('「$name」已就绪')));
        // 导入入口内的表单由activeSchoolProvider切换为确认页，保留首页返回栈。
        if (widget.onSchoolCreated != null) {
          widget.onSchoolCreated!(schoolId);
        } else if (!widget.forImport) {
          context.go('/');
        }
      }
    } catch (error) {
      messenger.showSnackBar(SnackBar(content: Text('创建失败：$error')));
      if (mounted) setState(() => _creating = false);
    }
  }
}
