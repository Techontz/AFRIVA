import 'dart:async';

import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/api_client.dart';
import '../../../core/theme.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';

/// Shared building blocks for the admin management screens.

typedef Json = Map<String, dynamic>;

Json asMap(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<Json> asList(Object? v) => v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Json>[];
num? asNum(Object? v) => v is num ? v : num.tryParse('${v ?? ''}');
String str(Object? v) => v == null ? '' : '$v';

/// "12 Mar 2026" (or with time).
String fmtDate(Object? iso, {bool time = false}) {
  final d = DateTime.tryParse(str(iso));
  if (d == null) return '-';
  return DateFormat(time ? 'd MMM y, HH:mm' : 'd MMM y').format(d.toLocal());
}

String fmtInt(num? v) => NumberFormat.decimalPattern('en').format((v ?? 0).round());

/// Card container with the app's rounded 16 surface.
class AdminCard extends StatelessWidget {
  const AdminCard({super.key, required this.child, this.onTap, this.padding = const EdgeInsets.all(14)});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadii.card),
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
    );
  }
}

/// Titled section card used on detail and settings screens.
class AdminSection extends StatelessWidget {
  const AdminSection({super.key, required this.title, required this.children, this.trailing, this.subtitle});
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AdminCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Expanded(child: Text(title, style: text.titleSmall!.copyWith(fontWeight: FontWeight.w800))),
              ?trailing,
            ]),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(subtitle!, style: text.bodySmall!.copyWith(color: AppColors.textDim)),
            ],
            const SizedBox(height: 12),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// Label / value row.
class InfoRow extends StatelessWidget {
  const InfoRow(this.label, this.value, {super.key, this.mono = false, this.copy = false});
  final String label;
  final String value;
  final bool mono;
  final bool copy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 130, child: Text(label, style: text.bodySmall!.copyWith(color: AppColors.textMuted))),
          Expanded(
            child: GestureDetector(
              onLongPress: copy && value.isNotEmpty
                  ? () {
                      Clipboard.setData(ClipboardData(text: value));
                      portalToast(context, tr(context, 'Copied', 'Imenakiliwa'));
                    }
                  : null,
              child: Text(
                value.isEmpty ? '-' : value,
                style: text.bodyMedium!.copyWith(
                  fontWeight: FontWeight.w600,
                  fontFamily: mono ? 'monospace' : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Coloured status chip (active / pending / paid / failed ...).
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key, this.label});
  final String status;
  final String? label;

  static Color colorFor(String s) => switch (s) {
        'active' || 'success' || 'paid' || 'approved' || 'ready' || 'published' || 'live' => const Color(0xFF22C55E),
        'pending' || 'ready_for_review' || 'processing' || 'uploading' => const Color(0xFFF5A524),
        'failed' || 'rejected' || 'suspended' || 'cancelled' || 'expired' => AppColors.primary,
        'super_admin' => AppColors.primary,
        'company' => const Color(0xFF3B82F6),
        _ => const Color(0xFF8A8A8A),
      };

  static String labelFor(BuildContext context, String s) => switch (s) {
        'active' => tr(context, 'Active', 'Hai'),
        'pending' => tr(context, 'Pending', 'Inasubiri'),
        'paid' => tr(context, 'Paid', 'Imelipwa'),
        'success' => tr(context, 'Success', 'Imefanikiwa'),
        'failed' => tr(context, 'Failed', 'Imeshindikana'),
        'rejected' => tr(context, 'Rejected', 'Imekataliwa'),
        'suspended' => tr(context, 'Suspended', 'Imesimamishwa'),
        'approved' => tr(context, 'Approved', 'Imeidhinishwa'),
        'ready_for_review' => tr(context, 'Ready for review', 'Tayari kukaguliwa'),
        'cancelled' => tr(context, 'Cancelled', 'Imeghairiwa'),
        'ready' => tr(context, 'Ready', 'Tayari'),
        'processing' => tr(context, 'Processing', 'Inachakatwa'),
        'viewer' => tr(context, 'Viewer', 'Mtazamaji'),
        'company' => tr(context, 'Studio', 'Studio'),
        'super_admin' => tr(context, 'Super admin', 'Msimamizi mkuu'),
        _ => s.isEmpty ? '-' : s.replaceAll('_', ' '),
      };

  @override
  Widget build(BuildContext context) {
    final c = colorFor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(AppRadii.pill)),
      child: Text(
        label ?? labelFor(context, status),
        style: TextStyle(color: c, fontSize: 11.5, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// Horizontal single-select filter chips. `null` value = "All".
class FilterChips extends StatelessWidget {
  const FilterChips({super.key, required this.options, required this.value, required this.onChanged});
  final List<(String?, String)> options;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 40,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (v, label) = options[i];
          final selected = v == value;
          return ChoiceChip(
            label: Text(label),
            selected: selected,
            showCheckmark: false,
            selectedColor: AppColors.primary,
            backgroundColor: AppColors.surface,
            side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
            labelStyle: TextStyle(
              color: selected ? Colors.white : AppColors.text,
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadii.pill)),
            onSelected: (_) => onChanged(v),
          );
        },
      ),
    );
  }
}

/// Search box with a small debounce.
class AdminSearchField extends StatefulWidget {
  const AdminSearchField({super.key, required this.hint, required this.onChanged});
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  State<AdminSearchField> createState() => _AdminSearchFieldState();
}

class _AdminSearchFieldState extends State<AdminSearchField> {
  Timer? _t;
  final _c = TextEditingController();

  @override
  void dispose() {
    _t?.cancel();
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      child: TextField(
        controller: _c,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: widget.hint,
          prefixIcon: const Icon(Icons.search_rounded),
          suffixIcon: ListenableBuilder(
            listenable: _c,
            builder: (context, _) => _c.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _c.clear();
                      widget.onChanged('');
                    },
                  ),
          ),
          isDense: true,
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadii.pill), borderSide: BorderSide.none),
        ),
        onChanged: (v) {
          _t?.cancel();
          _t = Timer(const Duration(milliseconds: 400), () => widget.onChanged(v.trim()));
        },
        onSubmitted: (v) {
          _t?.cancel();
          widget.onChanged(v.trim());
        },
      ),
    );
  }
}

/// Controller to reload a [PagedList] from outside (after create/edit).
class PagedListController {
  _PagedListState? _state;
  Future<void> reload() async => _state?._load(reset: true);

  /// Replaces a row in place (matched by `id`).
  void replace(Json row) => _state?._replace(row);
}

/// Paginated list with pull-to-refresh and load-more on scroll.
/// [query] must change identity (e.g. a new map) to trigger a reload; pass
/// a [ValueKey] built from the filters to rebuild instead.
class PagedList extends StatefulWidget {
  const PagedList({
    super.key,
    required this.path,
    required this.itemBuilder,
    this.query = const {},
    this.controller,
    this.header,
    this.emptyIcon = Icons.inbox_outlined,
    this.emptyTitle,
    this.onMeta,
    this.perPage = 25,
  });

  final String path;
  final Map<String, dynamic> query;
  final Widget Function(BuildContext context, Json row) itemBuilder;
  final PagedListController? controller;
  final Widget? header;
  final IconData emptyIcon;
  final String? emptyTitle;
  final ValueChanged<Json>? onMeta;
  final int perPage;

  @override
  State<PagedList> createState() => _PagedListState();
}

class _PagedListState extends State<PagedList> {
  final _rows = <Json>[];
  int _page = 0;
  int _lastPage = 1;
  bool _loading = true;
  bool _more = false;
  Object? _error;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    widget.controller?._state = this;
    _load(reset: true);
  }

  @override
  void didUpdateWidget(PagedList old) {
    super.didUpdateWidget(old);
    widget.controller?._state = this;
    if (old.path != widget.path || !_sameQuery(old.query, widget.query)) _load(reset: true);
  }

  bool _sameQuery(Map a, Map b) {
    if (a.length != b.length) return false;
    for (final k in a.keys) {
      if (a[k] != b[k]) return false;
    }
    return true;
  }

  void _replace(Json row) {
    final i = _rows.indexWhere((r) => r['id'] == row['id']);
    if (i >= 0) setState(() => _rows[i] = row);
  }

  Future<void> _load({bool reset = false}) async {
    final gen = ++_gen;
    if (reset) {
      setState(() {
        _loading = _rows.isEmpty;
        _error = null;
      });
    } else {
      setState(() => _more = true);
    }
    final page = reset ? 1 : _page + 1;
    try {
      final q = <String, dynamic>{'page': page, 'per_page': widget.perPage};
      widget.query.forEach((k, v) {
        if (v != null && '$v'.isNotEmpty) q[k] = v;
      });
      final (rows, meta) = await PortalApi.of(context).page(widget.path, query: q);
      if (!mounted || gen != _gen) return;
      setState(() {
        if (reset) _rows.clear();
        _rows.addAll(rows);
        _page = page;
        _lastPage = (asNum(meta['last_page']) ?? page).toInt();
      });
      widget.onMeta?.call(meta);
    } catch (e) {
      if (!mounted || gen != _gen) return;
      if (reset) {
        setState(() => _error = e);
      } else {
        portalError(context, e);
      }
    } finally {
      if (mounted && gen == _gen) {
        setState(() {
          _loading = false;
          _more = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final header = widget.header;
    Widget body;
    if (_loading && _rows.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null && _rows.isEmpty) {
      body = ErrorState(error: _error!, onRetry: () => _load(reset: true));
    } else {
      body = NotificationListener<ScrollNotification>(
        onNotification: (n) {
          if (n.metrics.pixels > n.metrics.maxScrollExtent - 300 && !_more && _page < _lastPage) _load();
          return false;
        },
        child: RefreshIndicator(
          onRefresh: () => _load(reset: true),
          child: _rows.isEmpty
              ? ScrollableFill(
                  child: StateMessage(
                    icon: widget.emptyIcon,
                    title: widget.emptyTitle ?? tr(context, 'Nothing here yet', 'Hakuna kitu bado'),
                    compact: true,
                  ),
                )
              : ListView.separated(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
                  itemCount: _rows.length + (_page < _lastPage ? 1 : 0),
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, i) {
                    if (i >= _rows.length) {
                      return const Padding(
                        padding: EdgeInsets.all(16),
                        child: Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
                      );
                    }
                    return widget.itemBuilder(context, _rows[i]);
                  },
                ),
        ),
      );
    }
    return Column(children: [?header, Expanded(child: body)]);
  }
}

/// Opens a scrollable bottom sheet for a form. Returns what the sheet pops.
Future<T?> showAdminSheet<T>(BuildContext context, {required String title, required Widget Function(BuildContext) builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.sheet))),
    builder: (c) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(c).bottom),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.9,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (c, scroll) => Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 8, 4),
              child: Row(children: [
                Expanded(
                  child: Text(title, style: Theme.of(c).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                ),
                IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => c.pop()),
              ]),
            ),
            Expanded(
              child: SingleChildScrollView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                child: builder(c),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Form state helper: per-field 422 errors and a busy flag.
mixin AdminFormState<W extends StatefulWidget> on State<W> {
  Map<String, String> fieldErrors = {};
  bool busy = false;

  String? err(String field) => fieldErrors[field];

  /// Runs [action]; maps 422 errors to fields; shows other errors in a snackbar.
  Future<bool> submit(Future<void> Function() action) async {
    setState(() {
      busy = true;
      fieldErrors = {};
    });
    try {
      await action();
      return true;
    } on ApiException catch (e) {
      if (!mounted) return false;
      if (e.isValidation && e.errors.isNotEmpty) {
        setState(() {
          fieldErrors = {
            for (final k in e.errors.keys)
              k.replaceFirst('settings.', ''): e.fieldError(k) ?? '',
          };
        });
      }
      portalError(context, e);
      return false;
    } catch (e) {
      if (mounted) portalError(context, e);
      return false;
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }
}

/// Text input with label and server error.
class AdminField extends StatelessWidget {
  const AdminField({
    super.key,
    required this.controller,
    required this.label,
    this.error,
    this.hint,
    this.helper,
    this.keyboard,
    this.maxLines = 1,
    this.obscure = false,
    this.mono = false,
    this.suffix,
  });

  final TextEditingController controller;
  final String label;
  final String? error;
  final String? hint;
  final String? helper;
  final TextInputType? keyboard;
  final int maxLines;
  final bool obscure;
  final bool mono;
  final Widget? suffix;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        keyboardType: keyboard ?? (maxLines > 1 ? TextInputType.multiline : null),
        maxLines: obscure ? 1 : maxLines,
        minLines: maxLines > 1 ? 2 : 1,
        obscureText: obscure,
        autocorrect: !obscure && !mono,
        style: mono ? const TextStyle(fontFamily: 'monospace', fontSize: 13.5) : null,
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          helperText: helper,
          helperMaxLines: 3,
          errorText: error,
          errorMaxLines: 3,
          suffixIcon: suffix,
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      ),
    );
  }
}

/// Dropdown with label and server error.
class AdminDropdown<T> extends StatelessWidget {
  const AdminDropdown({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.error,
  });
  final String label;
  final T? value;
  final List<(T, String)> items;
  final ValueChanged<T?> onChanged;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<T>(
        initialValue: items.any((i) => i.$1 == value) ? value : null,
        isExpanded: true,
        items: [for (final (v, l) in items) DropdownMenuItem(value: v, child: Text(l, overflow: TextOverflow.ellipsis))],
        onChanged: onChanged,
        decoration: InputDecoration(
          labelText: label,
          errorText: error,
          filled: true,
          fillColor: AppColors.surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
        ),
      ),
    );
  }
}

/// Switch row in a rounded box.
class AdminSwitch extends StatelessWidget {
  const AdminSwitch({super.key, required this.label, required this.value, required this.onChanged, this.hint, this.error});
  final String label;
  final String? hint;
  final String? error;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        child: SwitchListTile.adaptive(
          value: value,
          onChanged: onChanged,
          activeTrackColor: AppColors.primary,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          title: Text(label, style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600)),
          subtitle: hint == null && error == null
              ? null
              : Text(
                  error ?? hint!,
                  style: text.bodySmall!.copyWith(color: error != null ? AppColors.danger : AppColors.textDim),
                ),
        ),
      ),
    );
  }
}

/// Primary save button for sheets.
class SheetSaveButton extends StatelessWidget {
  const SheetSaveButton({super.key, required this.label, required this.onPressed, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: PillButton(label: label, onPressed: onPressed, loading: busy, expand: true),
    );
  }
}

/// Small grid of [PortalStat]s, two per row.
class StatGrid extends StatelessWidget {
  const StatGrid({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth > 600 ? 4 : 2;
      final w = (c.maxWidth - (cols - 1) * 8) / cols;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [for (final ch in children) SizedBox(width: w, child: ch)],
      );
    });
  }
}

/// Parses an int from a text field (null when blank).
int? intOrNull(TextEditingController c) => c.text.trim().isEmpty ? null : int.tryParse(c.text.trim());
num? numOrNull(TextEditingController c) => c.text.trim().isEmpty ? null : num.tryParse(c.text.trim());
String? textOrNull(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
