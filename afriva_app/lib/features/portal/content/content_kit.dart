import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../../core/theme.dart';
import '../portal_kit.dart';

/// Small shared pieces for the content portal screens (dramas, episodes,
/// dashboards, earnings). Built on top of `portal_kit.dart`.

// ---- JSON helpers -----------------------------------------------------------

Map<String, dynamic> asMap(Object? v) =>
    v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> asMaps(Object? v) => v is List
    ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
    : <Map<String, dynamic>>[];

num asNum(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;

int asInt(Object? v) => asNum(v).round();

String asStr(Object? v) => v == null ? '' : '$v';

/// "1,234".
String count(Object? v) =>
    asInt(v)
        .toString()
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

/// "1.2K", "3.4M" for tight stat tiles.
String compact(Object? v) {
  final n = asNum(v);
  if (n.abs() >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
  if (n.abs() >= 10000) return '${(n / 1000).toStringAsFixed(1)}K';
  return count(n);
}

/// "2026-11-26" (or the date part of an ISO timestamp); "-" when empty.
String shortDate(Object? v) {
  final s = asStr(v);
  if (s.isEmpty) return '-';
  final d = DateTime.tryParse(s);
  if (d == null) return s.length >= 10 ? s.substring(0, 10) : s;
  final l = d.toLocal();
  return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
}

String formatBytes(num n) {
  if (n <= 0) return '0 MB';
  if (n < 1024 * 1024) return '${(n / 1024).toStringAsFixed(0)} KB';
  if (n < 1024 * 1024 * 1024) {
    return '${(n / 1024 / 1024).toStringAsFixed(1)} MB';
  }
  return '${(n / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}

// ---- Layout -------------------------------------------------------------------

/// Rounded surface card with an optional title row.
class PortalCard extends StatelessWidget {
  const PortalCard({
    super.key,
    this.title,
    this.trailing,
    required this.child,
    this.padding = const EdgeInsets.all(16),
  });
  final String? title;
  final Widget? trailing;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Material (not a decorated Container) so ListTiles and switches inside
    // show their ink ripples.
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadii.card),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: double.infinity,
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      title!,
                      style: text.titleMedium!.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 12),
            ],
            child,
          ],
        ),
      ),
    );
  }
}

/// Two-column grid of [PortalStat] tiles.
class StatGrid extends StatelessWidget {
  const StatGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 700 ? 4 : 2;
        final w = (c.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final ch in children) SizedBox(width: w, child: ch)],
        );
      },
    );
  }
}

/// Coloured rounded label (status chips etc.).
class Chip2 extends StatelessWidget {
  const Chip2(this.label, {super.key, this.color, this.icon});
  final String label;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(AppRadii.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: c),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: c,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

const _green = Color(0xFF22C55E);
const _gold = Color(0xFFF5B301);
const _blue = Color(0xFF3B82F6);

Color get successColor => _green;
Color get goldColor => _gold;
Color get infoColor => _blue;

String dramaStatusLabel(BuildContext context, String s) => switch (s) {
  'published' => tr(context, 'Published', 'Imechapishwa'),
  'pending' => tr(context, 'In review', 'Inakaguliwa'),
  'rejected' => tr(context, 'Rejected', 'Imekataliwa'),
  _ => tr(context, 'Draft', 'Rasimu'),
};

class DramaStatusChip extends StatelessWidget {
  const DramaStatusChip(this.status, {super.key});
  final String? status;

  @override
  Widget build(BuildContext context) {
    final s = status ?? 'draft';
    final color = switch (s) {
      'published' => _green,
      'pending' => _gold,
      'rejected' => AppColors.danger,
      _ => AppColors.textMuted,
    };
    return Chip2(
      dramaStatusLabel(context, s),
      color: color,
      icon: s == 'pending' ? Icons.schedule_rounded : null,
    );
  }
}

/// Generic status chip for payouts / payments.
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String? status;

  @override
  Widget build(BuildContext context) {
    final s = status ?? '';
    final (label, color) = switch (s) {
      'paid' ||
      'success' ||
      'active' => (tr(context, 'Paid', 'Imelipwa'), _green),
      'pending' => (tr(context, 'Pending', 'Inasubiri'), _gold),
      'failed' ||
      'cancelled' ||
      'rejected' => (tr(context, 'Failed', 'Imeshindwa'), AppColors.danger),
      _ => (s, AppColors.textMuted),
    };
    return Chip2(
      s == 'success' ? tr(context, 'Success', 'Imefaulu') : label,
      color: color,
    );
  }
}

/// Section label used inside forms.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.hint});
  final String text;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            text,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textMuted,
            ),
          ),
          if (hint != null)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                hint!,
                style: TextStyle(fontSize: 11.5, color: AppColors.textDim),
              ),
            ),
        ],
      ),
    );
  }
}

/// Input decoration matching the app's rounded fields.
InputDecoration portalInput({
  String? hint,
  String? error,
  Widget? suffix,
  String? counter,
}) => InputDecoration(
  hintText: hint,
  errorText: error,
  errorMaxLines: 3,
  suffixIcon: suffix,
  counterText: counter,
  filled: true,
  fillColor: AppColors.surface2,
  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
  border: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide.none,
  ),
  enabledBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: BorderSide.none,
  ),
  focusedBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: AppColors.primary, width: 1.4),
  ),
  errorBorder: OutlineInputBorder(
    borderRadius: BorderRadius.circular(12),
    borderSide: const BorderSide(color: AppColors.danger, width: 1.2),
  ),
);

/// Segmented choice (two or more options) in the app style.
class Segmented<T> extends StatelessWidget {
  const Segmented({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
    this.enabled = true,
  });
  final T value;
  final List<(T, String)> options;
  final ValueChanged<T> onChanged;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surface2,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          for (final (v, label) in options)
            Expanded(
              child: GestureDetector(
                onTap: enabled ? () => onChanged(v) : null,
                child: AnimatedContainer(
                  duration: AppMotion.fast,
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 4,
                  ),
                  decoration: BoxDecoration(
                    color: v == value ? AppColors.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: v == value ? AppColors.text : AppColors.textDim,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Banner for a rejected drama's review note.
class ReviewNoteBanner extends StatelessWidget {
  const ReviewNoteBanner({
    super.key,
    required this.title,
    this.note,
    this.child,
  });
  final String title;
  final String? note;
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.danger.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(AppRadii.card),
        border: Border.all(color: AppColors.danger.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.error_outline_rounded,
                color: AppColors.danger,
                size: 18,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.danger,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if ((note ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              note!.trim(),
              style: TextStyle(color: AppColors.text, height: 1.4),
            ),
          ],
          if (child != null) ...[const SizedBox(height: 10), child!],
        ],
      ),
    );
  }
}

/// Minimal bar chart for a `[{date, value}]` daily series.
class MiniBars extends StatelessWidget {
  const MiniBars({
    super.key,
    required this.series,
    this.height = 90,
    this.color = AppColors.primary,
    this.format,
  });
  final List<Map<String, dynamic>> series;
  final double height;
  final Color color;
  final String Function(num)? format;

  @override
  Widget build(BuildContext context) {
    if (series.isEmpty) return const SizedBox.shrink();
    final values = series.map((e) => asNum(e['value'])).toList();
    final maxV = values.fold<num>(0, (a, b) => math.max(a, b));
    final total = values.fold<num>(0, (a, b) => a + b);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final v in values)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1),
                    child: FractionallySizedBox(
                      heightFactor: maxV <= 0 ? 0.02 : math.max(0.02, v / maxV),
                      alignment: Alignment.bottomCenter,
                      child: Container(
                        decoration: BoxDecoration(
                          color: v > 0 ? color : AppColors.surface2,
                          borderRadius: const BorderRadius.vertical(
                            top: Radius.circular(3),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Text(
              shortDate(series.first['date']),
              style: TextStyle(fontSize: 11, color: AppColors.textDim),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${tr(context, 'Total', 'Jumla')}: ${format?.call(total) ?? count(total)}',
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  color: AppColors.textMuted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              shortDate(series.last['date']),
              style: TextStyle(fontSize: 11, color: AppColors.textDim),
            ),
          ],
        ),
      ],
    );
  }
}

/// Key / value row used in lists on dashboards.
class KvRow extends StatelessWidget {
  const KvRow(this.label, this.value, {super.key, this.valueColor});
  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(label, style: TextStyle(color: AppColors.textMuted)),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: valueColor ?? AppColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

/// List-scroll wrapper so pull-to-refresh works even with short content.
class PortalList extends StatelessWidget {
  const PortalList({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(16, 8, 16, 32),
  });
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: padding,
      children: children,
    );
  }
}

/// "Field error" from any exception (validation 422).
String? fieldErr(Object? error, String field) =>
    error is ApiException ? error.fieldError(field) : null;
