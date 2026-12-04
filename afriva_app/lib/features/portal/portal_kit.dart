import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/api_client.dart';
import '../../core/theme.dart';
import '../../state/auth_state.dart';
import '../../widgets/states.dart';

/// Which portal the signed-in user manages: decides the API prefix
/// (`/admin/...` or `/studio/...`), like the website's `PortalScope`.
enum PortalScope { admin, studio }

extension PortalScopeX on PortalScope {
  String get prefix => this == PortalScope.admin ? '/admin' : '/studio';
}

/// The portal the current user may open, or null (viewers, pending studios).
/// Safe to call from callbacks and async loaders too (it does not listen);
/// screens that must rebuild on login/logout watch [AuthState] themselves.
PortalScope? portalScopeOf(BuildContext context) {
  final u = Provider.of<AuthState>(context, listen: false).user;
  if (u == null) return null;
  if (u.role == 'super_admin') return PortalScope.admin;
  if (u.role == 'company' && u.status == 'active') return PortalScope.studio;
  return null;
}

/// Portal strings live next to their screens (not in the ARB files) so the
/// portal can grow without touching the viewer app's translations.
/// Usage: `tr(context, 'Upload video', 'Pakia video')`.
String tr(BuildContext context, String en, String sw) =>
    Localizations.localeOf(context).languageCode == 'sw' ? sw : en;

/// Shared API access for portal screens. `ApiClient` unwraps nothing, so the
/// helpers return the decoded `data` (and `meta` for lists).
class PortalApi {
  PortalApi(this.api);
  final ApiClient api;

  static PortalApi of(BuildContext context) => PortalApi(context.read<ApiClient>());

  Future<dynamic> data(String path, {Map<String, dynamic>? query}) async =>
      (await api.getJson(path, query: query))['data'];

  /// Paginated list: returns (rows, meta).
  Future<(List<Map<String, dynamic>>, Map<String, dynamic>)> page(String path, {Map<String, dynamic>? query}) async {
    final body = await api.getJson(path, query: query);
    final rows = (body['data'] as List? ?? const []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    return (rows, Map<String, dynamic>.from(body['meta'] as Map? ?? const {}));
  }

  Future<dynamic> post(String path, {Object? body}) async => (await api.postJson(path, body: body))['data'];
  Future<dynamic> put(String path, {Object? body}) async => (await api.putJson(path, body: body))['data'];
  Future<dynamic> delete(String path) async => (await api.deleteJson(path))['data'];
}

/// Loads [load] once (and on [reload]); shows loading / error / content.
class PortalLoader<T> extends StatefulWidget {
  const PortalLoader({super.key, required this.load, required this.builder});
  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data, Future<void> Function() reload) builder;

  @override
  State<PortalLoader<T>> createState() => _PortalLoaderState<T>();
}

class _PortalLoaderState<T> extends State<PortalLoader<T>> {
  T? _data;
  Object? _error;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() {
      _loading = _data == null;
      _error = null;
    });
    try {
      final d = await widget.load();
      if (mounted) setState(() => _data = d);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading && _data == null) return const Center(child: CircularProgressIndicator());
    if (_error != null && _data == null) return ErrorState(error: _error!, onRetry: _reload);
    return RefreshIndicator(onRefresh: _reload, child: widget.builder(context, _data as T, _reload));
  }
}

/// Small metric card used on portal dashboards.
class PortalStat extends StatelessWidget {
  const PortalStat({super.key, required this.label, required this.value, this.icon, this.color});
  final String label;
  final String value;
  final IconData? icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(16)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (icon != null) Icon(icon, size: 18, color: color ?? AppColors.primary),
          if (icon != null) const SizedBox(height: 8),
          Text(value, style: text.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(label, style: text.labelSmall!.copyWith(color: AppColors.textMuted)),
        ],
      ),
    );
  }
}

/// Shows an error message from any exception in a snackbar.
void portalError(BuildContext context, Object e) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(errorMessage(e))));
}

void portalToast(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}

/// Asks for confirmation; resolves true on "yes".
Future<bool> portalConfirm(BuildContext context, String title, {String? message, bool danger = false}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: message == null ? null : Text(message),
      actions: [
        TextButton(onPressed: () => c.pop(false), child: Text(tr(context, 'Cancel', 'Ghairi'))),
        TextButton(
          onPressed: () => c.pop(true),
          child: Text(tr(context, 'Confirm', 'Thibitisha'), style: TextStyle(color: danger ? AppColors.danger : null)),
        ),
      ],
    ),
  );
  return ok ?? false;
}

/// "1,234,000 TZS".
String money(num? v, [String currency = 'TZS']) {
  final n = (v ?? 0).round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return '$n $currency';
}
