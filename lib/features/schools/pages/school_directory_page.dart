import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/glass/glass_form.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../models/school_directory_entry.dart';
import '../models/school_endpoint_entry.dart';
import '../services/school_directory.dart';
import '../services/school_endpoint_directory.dart';
import '../services/searchable_school_directory.dart';
import 'school_endpoint_page.dart';

/// null route result = cancel; a choice with no entry = explicit manual input.
class SchoolDirectoryChoice {
  const SchoolDirectoryChoice(this.entry, {this.endpoint});
  final SchoolDirectoryEntry? entry;
  final SchoolEndpointEntry? endpoint;
}

bool get canChooseDirectorySchool =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<SchoolDirectoryChoice?> chooseDirectorySchool(BuildContext context) =>
    Navigator.of(context).push<SchoolDirectoryChoice>(
      MaterialPageRoute(builder: (_) => const SchoolDirectoryPage()),
    );

class SchoolDirectoryPage extends ConsumerStatefulWidget {
  const SchoolDirectoryPage({
    super.key,
    this.onSelected,
    this.savedSchoolName,
    this.onUseSaved,
  });

  final ValueChanged<SchoolDirectoryChoice>? onSelected;
  final String? savedSchoolName;
  final VoidCallback? onUseSaved;

  @override
  ConsumerState<SchoolDirectoryPage> createState() =>
      _SchoolDirectoryPageState();
}

class _SchoolDirectoryPageState extends ConsumerState<SchoolDirectoryPage> {
  void _finish(SchoolDirectoryChoice choice) {
    if (widget.onSelected != null) {
      widget.onSelected!(choice);
    } else {
      Navigator.of(context).pop(choice);
    }
  }

  final _query = TextEditingController();
  bool _choosingEndpoint = false;

  Future<void> _chooseEndpoint(SchoolDirectoryEntry entry) async {
    if (_choosingEndpoint) return;
    setState(() => _choosingEndpoint = true);
    final choice = await Navigator.of(context).push<SchoolEndpointChoice>(
      MaterialPageRoute(builder: (_) => SchoolEndpointPage(school: entry)),
    );
    if (!mounted) return;
    setState(() => _choosingEndpoint = false);
    if (choice != null) {
      _finish(SchoolDirectoryChoice(entry, endpoint: choice.endpoint));
    }
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final directory = ref.watch(searchableSchoolDirectoryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('选择学校'),
        actions: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: palette.ink),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
      body: AmbientBackdrop(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: GlassTextField(
                controller: _query,
                onChanged: (_) => setState(() {}),
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '学校名称、简称或拼音',
                  hintStyle: TextStyle(color: palette.inkSecondary),
                  prefixIconColor: palette.inkSecondary,
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: '清空搜索',
                          onPressed: () => setState(_query.clear),
                          icon: const Icon(Icons.close_rounded),
                        ),
                ),
              ),
            ),
            Expanded(
              child: directory.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (_, _) => Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('学校入口列表暂时无法读取'),
                      TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: palette.ink,
                        ),
                        onPressed: () {
                          ref.invalidate(schoolDirectoryProvider);
                          ref.invalidate(schoolEndpointDirectoryProvider);
                          ref.invalidate(searchableSchoolDirectoryProvider);
                        },
                        child: const Text('重试'),
                      ),
                    ],
                  ),
                ),
                data: (value) {
                  final results = value.search(
                    _query.text,
                    limit: value.schools.entries.length,
                  );
                  if (results.isEmpty) {
                    return const Center(
                      child: Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(
                          '暂未找到已收录教务入口的学校。',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    );
                  }
                  return ListView.builder(
                    key: ValueKey(_query.text),
                    keyboardDismissBehavior:
                        ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    itemCount: results.length,
                    itemBuilder: (context, index) {
                      final entry = results[index];
                      return ListTile(
                        key: ValueKey(entry.id),
                        title: Text(
                          entry.name,
                          style: TextStyle(
                            color: palette.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Wrap(
                          spacing: 8,
                          runSpacing: 2,
                          children: [
                            for (final label in [
                              entry.province,
                              if (entry.city.isNotEmpty &&
                                  entry.city != entry.province)
                                entry.city,
                              entry.level,
                            ])
                              Text(
                                label,
                                style: TextStyle(color: palette.inkSecondary),
                              ),
                          ],
                        ),
                        trailing: Icon(
                          Icons.chevron_right_rounded,
                          color: palette.inkSecondary,
                        ),
                        onTap: _choosingEndpoint
                            ? null
                            : () => _chooseEndpoint(entry),
                      );
                    },
                  );
                },
              ),
            ),
            if (widget.onUseSaved != null && _query.text.isEmpty)
              ListTile(
                title: Text(widget.savedSchoolName!),
                subtitle: const Text('已保存的学校'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: widget.onUseSaved,
              ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      style: TextButton.styleFrom(
                        foregroundColor: palette.ink,
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: () =>
                          _finish(const SchoolDirectoryChoice(null)),
                      child: Text(
                        MediaQuery.textScalerOf(context).scale(15) > 18
                            ? '找不到我的学校？\n手动添加'
                            : '找不到我的学校？手动添加',
                        textAlign: TextAlign.center,
                      ),
                    ),
                    Text(
                      '学校入口列表持续完善，课程解析需在导入时确认。',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: 12,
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
