import 'package:material_ui/material_ui.dart';

import '../core/theme.dart';
import '../l10n/l10n.dart';

/// Safe renderer for the tiny Markdown subset used by drama / episode
/// descriptions: paragraphs separated by blank lines, `## ` headings,
/// `- ` bullet lines, `**bold**` and `*italic*`. Everything else is plain
/// text (no HTML, no links, no images).

enum DescBlockType { heading, paragraph, bullet }

class DescBlock {
  const DescBlock(this.type, this.text);
  final DescBlockType type;

  /// Raw inline text (may still contain `**` / `*` markers).
  final String text;

  @override
  bool operator ==(Object other) => other is DescBlock && other.type == type && other.text == text;

  @override
  int get hashCode => Object.hash(type, text);

  @override
  String toString() => 'DescBlock($type, $text)';
}

final _heading = RegExp(r'^#{1,6}(\s+|$)');
final _bullet = RegExp(r'^[-•]\s+');

/// Splits [source] into blocks. Consecutive non-special lines form one
/// paragraph (joined with spaces); blank lines end paragraphs.
List<DescBlock> parseDescription(String source) {
  final out = <DescBlock>[];
  final para = <String>[];
  void flush() {
    if (para.isNotEmpty) {
      out.add(DescBlock(DescBlockType.paragraph, para.join(' ')));
      para.clear();
    }
  }

  for (final raw in source.replaceAll('\r\n', '\n').replaceAll('\r', '\n').split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      flush();
    } else if (_heading.hasMatch(line)) {
      flush();
      final t = line.replaceFirst(_heading, '').trim();
      if (t.isNotEmpty) out.add(DescBlock(DescBlockType.heading, t));
    } else if (_bullet.hasMatch(line)) {
      flush();
      final t = line.replaceFirst(_bullet, '').trim();
      if (t.isNotEmpty) out.add(DescBlock(DescBlockType.bullet, t));
    } else {
      para.add(line);
    }
  }
  flush();
  return out;
}

/// One run of inline text with its emphasis.
class InlineRun {
  const InlineRun(this.text, {this.bold = false, this.italic = false});
  final String text;
  final bool bold;
  final bool italic;

  @override
  bool operator ==(Object other) =>
      other is InlineRun && other.text == text && other.bold == bold && other.italic == italic;

  @override
  int get hashCode => Object.hash(text, bold, italic);

  @override
  String toString() => 'InlineRun("$text"${bold ? ', bold' : ''}${italic ? ', italic' : ''})';
}

/// Parses `**bold**` and `*italic*` (nestable once). Unmatched markers stay
/// as literal text.
List<InlineRun> parseInline(String text) {
  final out = <InlineRun>[];
  void add(String t, bool bold, bool italic) {
    if (t.isEmpty) return;
    if (out.isNotEmpty && out.last.bold == bold && out.last.italic == italic) {
      out[out.length - 1] = InlineRun(out.last.text + t, bold: bold, italic: italic);
    } else {
      out.add(InlineRun(t, bold: bold, italic: italic));
    }
  }

  void italics(String s, bool bold) {
    var i = 0;
    while (i < s.length) {
      final open = s.indexOf('*', i);
      if (open < 0) break;
      final close = s.indexOf('*', open + 1);
      if (close < 0 || close == open + 1) break;
      add(s.substring(i, open), bold, false);
      add(s.substring(open + 1, close), bold, true);
      i = close + 1;
    }
    add(s.substring(i), bold, false);
  }

  var i = 0;
  while (i < text.length) {
    final open = text.indexOf('**', i);
    if (open < 0) break;
    final close = text.indexOf('**', open + 2);
    if (close < 0 || close == open + 2) break;
    italics(text.substring(i, open), false);
    italics(text.substring(open + 2, close), true);
    i = close + 2;
  }
  italics(text.substring(i), false);
  return out;
}

List<InlineSpan> _inlineSpans(String text) => [
      for (final r in parseInline(text))
        TextSpan(
          text: r.text,
          style: TextStyle(
            fontWeight: r.bold ? FontWeight.w700 : null,
            fontStyle: r.italic ? FontStyle.italic : null,
          ),
        ),
    ];

/// The whole description as one span tree (used for the collapsed preview,
/// so `maxLines` + ellipsis work across blocks).
TextSpan descriptionSpan(List<DescBlock> blocks, {required TextStyle body, required TextStyle heading}) {
  final children = <InlineSpan>[];
  for (var i = 0; i < blocks.length; i++) {
    final b = blocks[i];
    if (i > 0) children.add(TextSpan(text: b.type == DescBlockType.bullet && blocks[i - 1].type == DescBlockType.bullet ? '\n' : '\n\n'));
    switch (b.type) {
      case DescBlockType.heading:
        children.add(TextSpan(style: heading, children: _inlineSpans(b.text)));
      case DescBlockType.bullet:
        children.add(TextSpan(children: [const TextSpan(text: '•  '), ..._inlineSpans(b.text)]));
      case DescBlockType.paragraph:
        children.add(TextSpan(children: _inlineSpans(b.text)));
    }
  }
  return TextSpan(style: body, children: children);
}

/// Renders a description fully, block by block (bullets get a hanging indent).
class RichDescription extends StatelessWidget {
  const RichDescription(this.source, {super.key, this.style});

  final String source;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final blocks = parseDescription(source);
    if (blocks.isEmpty) return const SizedBox.shrink();
    final body = style ?? _bodyStyle(context);
    final heading = _headingStyle(context, body);
    final children = <Widget>[];
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      if (i > 0) {
        final tight = b.type == DescBlockType.bullet && blocks[i - 1].type == DescBlockType.bullet;
        children.add(SizedBox(height: tight ? 4 : (b.type == DescBlockType.heading ? 16 : 10)));
      }
      final span = TextSpan(style: b.type == DescBlockType.heading ? heading : body, children: _inlineSpans(b.text));
      children.add(switch (b.type) {
        DescBlockType.bullet => Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('•', style: body),
              const SizedBox(width: 8),
              Expanded(child: Text.rich(span)),
            ],
          ),
        _ => Text.rich(span),
      });
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
  }
}

TextStyle _bodyStyle(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium!.copyWith(fontSize: 15, height: 1.45, color: AppColors.textMuted);

TextStyle _headingStyle(BuildContext context, TextStyle body) =>
    body.copyWith(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text, height: 1.3);

/// A description collapsed to [collapsedLines] lines with "Show more" /
/// "Show less". Renders nothing when [source] is empty.
class CollapsibleDescription extends StatefulWidget {
  const CollapsibleDescription(this.source, {super.key, this.collapsedLines = 6});

  final String source;
  final int collapsedLines;

  @override
  State<CollapsibleDescription> createState() => _CollapsibleDescriptionState();
}

class _CollapsibleDescriptionState extends State<CollapsibleDescription> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final blocks = parseDescription(widget.source);
    if (blocks.isEmpty) return const SizedBox.shrink();
    final l = context.l10n;
    final body = _bodyStyle(context);
    final span = descriptionSpan(blocks, body: body, heading: _headingStyle(context, body));
    return LayoutBuilder(builder: (context, box) {
      final painter = TextPainter(
        text: span,
        maxLines: widget.collapsedLines,
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout(maxWidth: box.maxWidth);
      final overflows = painter.didExceedMaxLines;
      painter.dispose();
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: overflows ? () => setState(() => _open = !_open) : null,
        child: AnimatedSize(
          duration: AppMotion.slow,
          curve: AppMotion.curve,
          alignment: Alignment.topCenter,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (_open)
                RichDescription(widget.source, style: body)
              else
                Text.rich(span, maxLines: widget.collapsedLines, overflow: TextOverflow.ellipsis),
              if (overflows) ...[
                const SizedBox(height: 6),
                Text(
                  _open ? l.showLess : l.showMore,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.text),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}
