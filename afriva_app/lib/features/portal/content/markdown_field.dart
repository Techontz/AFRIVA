import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/rich_description.dart';
import '../portal_kit.dart';
import 'content_kit.dart';

/// Multiline description editor for the small Markdown subset the API accepts
/// (## headings, **bold**, *italic*, - lists, blank-line paragraphs), with a
/// formatting toolbar and a live preview rendered like the viewer app.
class MarkdownField extends StatefulWidget {
  const MarkdownField({
    super.key,
    required this.controller,
    this.maxLength = 50000,
    this.minLines = 6,
    this.hint,
    this.error,
    this.enabled = true,
  });

  final TextEditingController controller;
  final int maxLength;
  final int minLines;
  final String? hint;
  final String? error;
  final bool enabled;

  @override
  State<MarkdownField> createState() => _MarkdownFieldState();
}

class _MarkdownFieldState extends State<MarkdownField> {
  bool _preview = false;

  TextEditingController get _c => widget.controller;

  /// Wraps the selection with [left]/[right] (or inserts them around the caret).
  void _wrap(String left, String right) {
    final v = _c.value;
    final sel = v.selection.isValid
        ? v.selection
        : TextSelection.collapsed(offset: v.text.length);
    final picked = sel.textInside(v.text);
    final text = v.text.replaceRange(sel.start, sel.end, '$left$picked$right');
    _c.value = TextEditingValue(
      text: text,
      selection: picked.isEmpty
          ? TextSelection.collapsed(offset: sel.start + left.length)
          : TextSelection(
              baseOffset: sel.start + left.length,
              extentOffset: sel.start + left.length + picked.length,
            ),
    );
  }

  /// Prefixes the current line with [prefix].
  void _line(String prefix) {
    final v = _c.value;
    final at = v.selection.isValid ? v.selection.start : v.text.length;
    final start = at == 0 ? 0 : v.text.lastIndexOf('\n', at - 1) + 1;
    if (v.text.startsWith(prefix, start)) return;
    _c.value = TextEditingValue(
      text: v.text.replaceRange(start, start, prefix),
      selection: TextSelection.collapsed(offset: at + prefix.length),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget tool(IconData icon, String tip, VoidCallback onTap) => IconButton(
      tooltip: tip,
      visualDensity: VisualDensity.compact,
      icon: Icon(icon, size: 20, color: AppColors.textMuted),
      onPressed: widget.enabled && !_preview ? onTap : null,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Wraps onto two lines on narrow phones instead of overflowing.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 6,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                tool(
                  Icons.format_bold_rounded,
                  tr(context, 'Bold', 'Herufi nzito'),
                  () => _wrap('**', '**'),
                ),
                tool(
                  Icons.format_italic_rounded,
                  tr(context, 'Italic', 'Mlalo'),
                  () => _wrap('*', '*'),
                ),
                tool(
                  Icons.title_rounded,
                  tr(context, 'Heading', 'Kichwa'),
                  () => _line('## '),
                ),
                tool(
                  Icons.format_list_bulleted_rounded,
                  tr(context, 'List', 'Orodha'),
                  () => _line('- '),
                ),
              ],
            ),
            SizedBox(
              width: 170,
              child: Segmented<bool>(
                value: _preview,
                options: [
                  (false, tr(context, 'Write', 'Andika')),
                  (true, tr(context, 'Preview', 'Hakiki')),
                ],
                onChanged: (v) => setState(() => _preview = v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_preview)
          Container(
            constraints: BoxConstraints(minHeight: widget.minLines * 22.0),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surface2,
              borderRadius: BorderRadius.circular(12),
            ),
            child: _c.text.trim().isEmpty
                ? Text(
                    tr(
                      context,
                      'Nothing to preview yet.',
                      'Hakuna cha kuhakiki bado.',
                    ),
                    style: TextStyle(color: AppColors.textDim),
                  )
                : RichDescription(_c.text),
          )
        else
          TextField(
            controller: _c,
            enabled: widget.enabled,
            minLines: widget.minLines,
            maxLines: 18,
            maxLength: widget.maxLength,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            decoration: portalInput(hint: widget.hint, error: widget.error),
          ),
        if (_preview && widget.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              widget.error!,
              style: const TextStyle(color: AppColors.danger, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
