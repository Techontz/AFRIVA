import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/states.dart';
import '../portal_kit.dart';
import 'content_kit.dart';
import 'drama_form.dart';

/// `/portal/dramas/new` and `/portal/dramas/:id`: the drama form plus, for an
/// existing drama, its episodes entry point, admin review actions and delete.
class DramaEditScreen extends StatefulWidget {
  const DramaEditScreen({super.key, this.dramaId});
  final int? dramaId;

  @override
  State<DramaEditScreen> createState() => _DramaEditScreenState();
}

class _DramaEditScreenState extends State<DramaEditScreen> {
  Map<String, dynamic>? _drama;
  bool _loading = false;
  Object? _error;
  bool _busy = false;
  int _rev = 0;

  bool get _isNew => widget.dramaId == null;

  @override
  void initState() {
    super.initState();
    if (!_isNew) {
      _loading = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _load());
    }
  }

  String get _prefix => portalScopeOf(context)?.prefix ?? '/studio';

  Future<void> _load() async {
    setState(() {
      _loading = _drama == null;
      _error = null;
    });
    try {
      final d = asMap(
        await PortalApi.of(context).data('$_prefix/dramas/${widget.dramaId}'),
      );
      if (mounted) {
        setState(() {
          // Rebuild the form only on first load or when the status moved
          // elsewhere, so a refresh doesn't wipe unsaved edits.
          if (_drama == null || _drama!['status'] != d['status']) _rev++;
          _drama = d;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _approve() async {
    final d = _drama!;
    if (!await portalConfirm(
      context,
      tr(context, 'Approve "${d['title']}"?', 'Idhinisha "${d['title']}"?'),
      message: tr(
        context,
        'It goes live for viewers right away.',
        'Itaonekana kwa watazamaji mara moja.',
      ),
    )) {
      return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    try {
      final res = asMap(
        await PortalApi.of(context).post('/admin/dramas/${d['id']}/approve'),
      );
      if (!mounted) return;
      setState(() {
        _drama = {...d, ...res, 'status': res['status'] ?? 'published'};
        _rev++;
      });
      portalToast(
        context,
        tr(context, 'Approved and published.', 'Imeidhinishwa na kuchapishwa.'),
      );
    } catch (e) {
      if (mounted) portalError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    final d = _drama!;
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => _RejectDialog(title: asStr(d['title'])),
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final res = asMap(
        await PortalApi.of(context)
            .post('/admin/dramas/${d['id']}/reject', body: {'reason': reason}),
      );
      if (!mounted) return;
      setState(() {
        _drama = {
          ...d,
          ...res,
          'status': res['status'] ?? 'rejected',
          'review_note': res['review_note'] ?? reason,
        };
        _rev++;
      });
      portalToast(
        context,
        tr(context, 'Sent back to the studio.', 'Imerudishwa kwa studio.'),
      );
    } catch (e) {
      if (mounted) portalError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final d = _drama!;
    final ok = await portalConfirm(
      context,
      tr(context, 'Delete "${d['title']}"?', 'Futa "${d['title']}"?'),
      message: tr(
        context,
        'The drama and all its episodes and videos are removed. This cannot be undone.',
        'Tamthilia, episode zake zote na video zitafutwa. Haiwezi kurudishwa.',
      ),
      danger: true,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await PortalApi.of(context).delete('$_prefix/dramas/${d['id']}');
      if (!mounted) return;
      portalToast(
        context,
        tr(context, 'Drama deleted.', 'Tamthilia imefutwa.'),
      );
      context.pop();
    } catch (e) {
      if (mounted) {
        portalError(context, e);
        setState(() => _busy = false);
      }
    }
  }

  void _onSaved(Map<String, dynamic> saved, bool created) {
    if (created) {
      final id = saved['id'];
      if (id != null) {
        context.pushReplacement('/portal/dramas/$id/episodes');
      } else {
        context.pop();
      }
      return;
    }
    setState(() => _drama = {...?_drama, ...saved});
  }

  @override
  Widget build(BuildContext context) {
    final d = _drama;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isNew
              ? tr(context, 'New drama', 'Tamthilia mpya')
              : (asStr(d?['title']).isEmpty
                    ? tr(context, 'Drama', 'Tamthilia')
                    : asStr(d!['title'])),
        ),
        actions: [
          if (d != null)
            IconButton(
              tooltip: tr(context, 'Delete', 'Futa'),
              onPressed: _busy ? null : _delete,
              icon: const Icon(Icons.delete_outline_rounded),
            ),
        ],
      ),
      body: _body(),
    );
  }

  Widget _body() {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null && _drama == null) {
      return ErrorState(error: _error!, onRetry: _load);
    }
    final d = _drama;
    final admin = portalScopeOf(context) == PortalScope.admin;
    final status = asStr(d?['status']);
    final children = <Widget>[
      if (d != null) ...[
        if (admin && (status == 'pending' || status == 'rejected')) ...[
          _reviewCard(d, status),
          const SizedBox(height: 14),
        ],
        if (!admin && status == 'rejected') ...[
          ReviewNoteBanner(
            title: tr(
              context,
              'Changes requested by Afriva',
              'Afriva wameomba marekebisho',
            ),
            note: asStr(d['review_note']),
            child: Text(
              tr(
                context,
                'Fix the drama, then choose "Submit for review" and save.',
                'Rekebisha tamthilia, kisha chagua "Tuma kwa ukaguzi" na uhifadhi.',
              ),
              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
            ),
          ),
          const SizedBox(height: 14),
        ],
        _episodesCard(d),
        const SizedBox(height: 14),
      ],
      DramaForm(key: ValueKey('form-$_rev'), drama: d, onSaved: _onSaved),
    ];
    final list = ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: children,
    );
    return d == null ? list : RefreshIndicator(onRefresh: _load, child: list);
  }

  Widget _episodesCard(Map<String, dynamic> d) {
    final eps = asMaps(d['episodes']);
    final n = eps.isNotEmpty ? eps.length : asInt(d['total_episodes']);
    return Material(
      color: AppColors.primary,
      borderRadius: BorderRadius.circular(AppRadii.card),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadii.card),
        onTap: () async {
          await context.push('/portal/dramas/${d['id']}/episodes');
          if (mounted) _load();
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            const Icon(Icons.video_call_rounded, color: Colors.white, size: 30),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  tr(context, 'Episodes & videos', 'Episode na video'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 16),
                ),
                const SizedBox(height: 2),
                Text(
                  tr(context, '$n episodes · tap to add an episode and upload its video',
                      'Episode $n · gusa kuongeza episode na kupakia video yake'),
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Colors.white),
          ]),
        ),
      ),
    );
  }

  Widget _reviewCard(Map<String, dynamic> d, String status) {
    return PortalCard(
      title: status == 'pending'
          ? tr(context, 'Waiting for your review', 'Inasubiri ukaguzi wako')
          : tr(context, 'Rejected', 'Imekataliwa'),
      trailing: DramaStatusChip(status),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (asStr(d['submitted_at']).isNotEmpty)
            Text(
              '${tr(context, 'Submitted', 'Ilitumwa')}: ${shortDate(d['submitted_at'])}',
              style: TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          if (status == 'rejected' && asStr(d['review_note']).isNotEmpty) ...[
            const SizedBox(height: 8),
            ReviewNoteBanner(
              title: tr(
                context,
                'Reason sent to the studio',
                'Sababu iliyotumwa kwa studio',
              ),
              note: asStr(d['review_note']),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: PillButton(
                  label: tr(context, 'Approve', 'Idhinisha'),
                  icon: Icons.check_rounded,
                  height: 44,
                  loading: _busy,
                  onPressed: _approve,
                ),
              ),
              if (status == 'pending') ...[
                const SizedBox(width: 10),
                Expanded(
                  child: PillButton(
                    label: tr(context, 'Reject', 'Kataa'),
                    icon: Icons.close_rounded,
                    secondary: true,
                    height: 44,
                    onPressed: _busy ? null : _reject,
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

class _RejectDialog extends StatefulWidget {
  const _RejectDialog({required this.title});
  final String title;

  @override
  State<_RejectDialog> createState() => _RejectDialogState();
}

class _RejectDialogState extends State<_RejectDialog> {
  final _c = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(
        tr(context, 'Reject "${widget.title}"', 'Kataa "${widget.title}"'),
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr(
              context,
              'Tell the studio what to fix. They will see this note.',
              'Waambie studio warekebishe nini. Wataona maoni haya.',
            ),
            style: TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _c,
            autofocus: true,
            minLines: 3,
            maxLines: 6,
            maxLength: 1000,
            decoration: portalInput(
              hint: tr(context, 'Reason', 'Sababu'),
              error: _error,
            ),
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(tr(context, 'Cancel', 'Ghairi')),
        ),
        TextButton(
          onPressed: () {
            final t = _c.text.trim();
            if (t.isEmpty) {
              setState(
                () => _error = tr(
                  context,
                  'A reason is required.',
                  'Sababu inahitajika.',
                ),
              );
              return;
            }
            Navigator.of(context).pop(t);
          },
          child: Text(
            tr(context, 'Reject', 'Kataa'),
            style: const TextStyle(color: AppColors.danger),
          ),
        ),
      ],
    );
  }
}
