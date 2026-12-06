import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/ambient_backdrop.dart';
import '../models/school_directory_entry.dart';
import '../models/school_endpoint_entry.dart';
import '../services/school_endpoint_directory.dart';

const missingSchoolEndpointMessage = '暂未收录已核验的教务入口，你仍可手动输入学校教务系统网址。';

/// Null route result means cancellation; an empty choice is explicit manual use.
class SchoolEndpointChoice {
  const SchoolEndpointChoice(this.endpoint);
  final SchoolEndpointEntry? endpoint;
}

class SchoolEndpointPage extends ConsumerStatefulWidget {
  const SchoolEndpointPage({super.key, required this.school});
  final SchoolDirectoryEntry school;

  @override
  ConsumerState<SchoolEndpointPage> createState() => _SchoolEndpointPageState();
}

class _SchoolEndpointPageState extends ConsumerState<SchoolEndpointPage> {
  String? _selectedId;

  void _confirm() {
    final selected = ref
        .read(schoolEndpointDirectoryProvider)
        .asData
        ?.value
        .recommendedFor(widget.school.id)
        .where((entry) => entry.endpointId == _selectedId)
        .firstOrNull;
    if (selected == null) {
      setState(() => _selectedId = null);
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('该入口目前无法推荐，请重新选择或手动输入。')));
      return;
    }
    Navigator.of(context).pop(SchoolEndpointChoice(selected));
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppTheme.paletteOf(context);
    final directory = ref.watch(schoolEndpointDirectoryProvider);
    final entries =
        directory.asData?.value.recommendedFor(widget.school.id) ??
        <SchoolEndpointEntry>[];
    // Resolve from the latest validated catalog, never retain a stale object.
    final selected = entries
        .where((e) => e.endpointId == _selectedId)
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('选择教务入口'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            style: TextButton.styleFrom(foregroundColor: palette.ink),
            child: const Text('取消'),
          ),
        ],
      ),
      body: AmbientBackdrop(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          children: [
            Text(
              widget.school.name,
              style: TextStyle(
                color: palette.ink,
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.school.regionLabel,
              style: TextStyle(color: palette.inkSecondary),
            ),
            const SizedBox(height: 20),
            if (directory.isLoading)
              const Center(child: CircularProgressIndicator())
            else if (directory.hasError) ...[
              const Text('教务入口目录暂时无法读取，请手动输入网址。'),
              TextButton(
                onPressed: () =>
                    ref.invalidate(schoolEndpointDirectoryProvider),
                child: const Text('重试'),
              ),
            ] else if (entries.isEmpty)
              const Text(missingSchoolEndpointMessage)
            else ...[
              Text(
                '来源已核验；登录、协议和课程导入尚未验证。',
                style: TextStyle(color: palette.inkSecondary),
              ),
              const SizedBox(height: 12),
              for (final entry in entries)
                ListTile(
                  key: ValueKey(entry.endpointId),
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _selectedId == entry.endpointId
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: palette.ink,
                  ),
                  title: Text(entry.displayName),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(Uri.parse(entry.url).authority),
                      SelectableText(entry.url),
                      const SizedBox(height: 4),
                      Text('来源：${entry.sourceUrl}'),
                      if (entry.accessNotes.isNotEmpty)
                        Text(entry.accessNotes.join('\n')),
                    ],
                  ),
                  onTap: () => setState(() => _selectedId = entry.endpointId),
                ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (entries.isNotEmpty)
                FilledButton(
                  onPressed: selected == null ? null : _confirm,
                  child: const Text('使用所选入口'),
                ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: palette.ink),
                onPressed: () =>
                    Navigator.of(context).pop(const SchoolEndpointChoice(null)),
                child: const Text('手动输入教务网址'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// No storage write: the caller applies this result only to an unconfirmed form.
Future<String?> confirmSchoolEndpointUrl(
  BuildContext context, {
  required String savedUrl,
  required String selectedUrl,
}) async {
  if (savedUrl.isEmpty || savedUrl == selectedUrl) return selectedUrl;
  return showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('选择教务网址'),
      content: Text('当前网址：$savedUrl\n\n所选入口：$selectedUrl'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('取消'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, savedUrl),
          child: const Text('保留当前网址'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, selectedUrl),
          child: const Text('使用所选入口'),
        ),
      ],
    ),
  );
}
