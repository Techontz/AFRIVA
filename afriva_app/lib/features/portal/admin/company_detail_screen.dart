import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/buttons.dart';
import '../../../widgets/net_image.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';
import 'companies_screen.dart';
import 'company_form.dart';
import 'company_media.dart';

/// Admin > Company detail: profile, stats, request to post review, payouts.
class AdminCompanyDetailScreen extends StatefulWidget {
  const AdminCompanyDetailScreen({super.key, required this.id});
  final int id;

  @override
  State<AdminCompanyDetailScreen> createState() => _AdminCompanyDetailScreenState();
}

class _AdminCompanyDetailScreenState extends State<AdminCompanyDetailScreen> {
  Key _key = UniqueKey();
  Json? _company;

  Future<(Json, Json?)> _load() async {
    final api = PortalApi.of(context);
    final company = asMap(await api.data('/admin/companies/${widget.id}'));
    Json? stats;
    try {
      stats = asMap(await api.data('/admin/companies/${widget.id}/stats'));
    } catch (_) {
      stats = null;
    }
    if (mounted) setState(() => _company = company);
    return (company, stats);
  }

  void _refresh() => setState(() => _key = UniqueKey());

  Future<void> _edit() async {
    if (_company == null) return;
    final saved = await showCompanyForm(context, company: _company);
    if (saved != null) _refresh();
  }

  Future<void> _delete() async {
    final ok = await portalConfirm(
      context,
      tr(context, 'Delete this company?', 'Futa kampuni hii?'),
      message: tr(context, 'Its studio logins, dramas and request data are removed. This cannot be undone.',
          'Akaunti za studio, tamthilia na taarifa za ombi zitafutwa. Haiwezi kurudishwa.'),
      danger: true,
    );
    if (!ok || !mounted) return;
    try {
      await PortalApi.of(context).delete('/admin/companies/${widget.id}');
      if (!mounted) return;
      portalToast(context, tr(context, 'Company deleted', 'Kampuni imefutwa'));
      context.pop();
    } catch (e) {
      if (mounted) portalError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(str(_company?['name']).isEmpty ? tr(context, 'Company', 'Kampuni') : str(_company!['name'])),
        actions: [
          IconButton(tooltip: tr(context, 'Edit', 'Hariri'), icon: const Icon(Icons.edit_outlined), onPressed: _edit),
          PopupMenuButton<String>(
            onSelected: (v) {
              if (v == 'delete') _delete();
            },
            itemBuilder: (c) => [
              PopupMenuItem(
                value: 'delete',
                child: Text(tr(c, 'Delete company', 'Futa kampuni'), style: const TextStyle(color: AppColors.danger)),
              ),
            ],
          ),
        ],
      ),
      body: PortalLoader<(Json, Json?)>(
        key: _key,
        load: _load,
        builder: (context, data, reload) {
          final (company, stats) = data;
          return _Body(company: company, stats: stats, onChanged: _refresh);
        },
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.company, required this.stats, required this.onChanged});
  final Json company;
  final Json? stats;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final owner = asMap(company['owner']);
    final payout = asMap(company['payout']);
    final app = company['application'] == null ? null : asMap(company['application']);
    final id = (asNum(company['id']) ?? 0).toInt();
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        Row(children: [
          CompanyLogo(url: str(company['logo_url']), name: str(company['name']), size: 64),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(str(company['name']), style: text.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Wrap(spacing: 6, children: [
                StatusPill(str(company['status'])),
                if (app != null) StatusPill(str(app['review_status'])),
              ]),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        if (app != null && str(company['status']) == 'pending') _ReviewActions(company: company, app: app, onChanged: onChanged),
        if (stats != null) _Stats(stats: stats!),
        AdminSection(title: tr(context, 'Profile', 'Wasifu'), children: [
          InfoRow(tr(context, 'Slug', 'Slug'), str(company['slug']), mono: true),
          InfoRow(tr(context, 'Email', 'Barua pepe'), str(company['email']), copy: true),
          InfoRow(tr(context, 'Phone', 'Simu'), str(company['phone']), copy: true),
          InfoRow(tr(context, 'Country', 'Nchi'), str(company['country'])),
          InfoRow(tr(context, 'Revenue share', 'Mgao wa mapato'), '${asNum(company['revenue_share_percent']) ?? 0}%'),
          InfoRow(tr(context, 'Created', 'Imeundwa'), fmtDate(company['created_at'])),
          if (str(company['description']).isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(str(company['description']), style: text.bodyMedium!.copyWith(color: AppColors.textMuted)),
          ],
        ]),
        AdminSection(title: tr(context, 'Owner', 'Mmiliki'), children: [
          InfoRow(tr(context, 'Name', 'Jina'), str(owner['name'])),
          InfoRow(tr(context, 'Email', 'Barua pepe'), str(owner['email']), copy: true),
          InfoRow(tr(context, 'Phone', 'Simu'), str(owner['phone']), copy: true),
        ]),
        AdminSection(title: tr(context, 'Payout details', 'Taarifa za malipo'), children: [
          InfoRow(
            tr(context, 'Method', 'Njia'),
            switch (str(payout['method'])) {
              'mobile_money' => tr(context, 'Mobile money', 'Pesa ya simu'),
              'bank' => tr(context, 'Bank', 'Benki'),
              _ => '',
            },
          ),
          if (str(payout['method']) == 'mobile_money') InfoRow(tr(context, 'Network', 'Mtandao'), providerLabel(str(payout['provider']))),
          if (str(payout['method']) == 'bank') InfoRow(tr(context, 'Bank', 'Benki'), str(payout['bank_name'])),
          InfoRow(tr(context, 'Account name', 'Jina la akaunti'), str(payout['account_name'])),
          InfoRow(tr(context, 'Account number', 'Namba ya akaunti'), str(payout['account_number']), mono: true, copy: true),
        ]),
        if (app != null) _Application(companyId: id, app: app),
        if (stats != null && asList(stats!['dramas']).isNotEmpty) _Dramas(dramas: asList(stats!['dramas'])),
      ],
    );
  }
}

class _Stats extends StatelessWidget {
  const _Stats({required this.stats});
  final Json stats;

  @override
  Widget build(BuildContext context) {
    final views = asMap(stats['views']);
    final earn = asMap(stats['earnings']);
    final bySource = asMap(earn['by_source']);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        StatGrid(children: [
          PortalStat(label: tr(context, 'Total views', 'Mitazamo yote'), value: fmtInt(asNum(views['total'])), icon: Icons.visibility_outlined),
          PortalStat(label: tr(context, 'Views (30 days)', 'Mitazamo (siku 30)'), value: fmtInt(asNum(views['last_30d'])), icon: Icons.trending_up_rounded),
          PortalStat(label: tr(context, 'Unique watchers', 'Watazamaji tofauti'), value: fmtInt(asNum(stats['unique_watchers'])), icon: Icons.people_outline),
          PortalStat(
            label: tr(context, 'Dramas / episodes', 'Tamthilia / episode'),
            value: '${fmtInt(asNum(stats['dramas_count']))} / ${fmtInt(asNum(stats['episodes_count']))}',
            icon: Icons.movie_outlined,
          ),
          PortalStat(label: tr(context, 'Total earnings', 'Mapato yote'), value: money(asNum(earn['total'])), icon: Icons.account_balance_wallet_outlined),
          PortalStat(label: tr(context, 'This month', 'Mwezi huu'), value: money(asNum(earn['month'])), icon: Icons.calendar_month_outlined),
          PortalStat(label: tr(context, 'Paid out', 'Yaliyolipwa'), value: money(asNum(earn['paid_out'])), icon: Icons.payments_outlined),
          PortalStat(label: tr(context, 'Balance due', 'Salio linalodaiwa'), value: money(asNum(earn['pending_payout'])), icon: Icons.hourglass_bottom_rounded),
        ]),
        if (bySource.isNotEmpty) ...[
          const SizedBox(height: 8),
          AdminCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tr(context, 'Earnings by source', 'Mapato kwa chanzo'),
                  style: Theme.of(context).textTheme.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              for (final e in bySource.entries) InfoRow(e.key.replaceAll('_', ' '), money(asNum(e.value))),
            ]),
          ),
        ],
      ]),
    );
  }
}

class _Dramas extends StatelessWidget {
  const _Dramas({required this.dramas});
  final List<Json> dramas;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return AdminSection(title: tr(context, 'Dramas', 'Tamthilia'), children: [
      for (final d in dramas)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: SizedBox(width: 40, height: 56, child: NetImage(str(d['poster_url']), memCacheWidth: 120)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(str(d['title']), maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  '${fmtInt(asNum(d['episodes']))} ep · ${fmtInt(asNum(d['views']))} ${tr(context, 'views', 'mitazamo')} · '
                  '${fmtInt(asNum(d['watchers']))} ${tr(context, 'watchers', 'watazamaji')}',
                  style: text.labelSmall!.copyWith(color: AppColors.textDim),
                ),
              ]),
            ),
            const SizedBox(width: 6),
            Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              StatusPill(str(d['status'])),
              const SizedBox(height: 4),
              Text(money(asNum(d['earnings'])), style: text.labelSmall!.copyWith(fontWeight: FontWeight.w700)),
            ]),
          ]),
        ),
    ]);
  }
}

/// Approve / reject a pending request to post.
class _ReviewActions extends StatefulWidget {
  const _ReviewActions({required this.company, required this.app, required this.onChanged});
  final Json company;
  final Json app;
  final VoidCallback onChanged;

  @override
  State<_ReviewActions> createState() => _ReviewActionsState();
}

class _ReviewActionsState extends State<_ReviewActions> {
  bool _busy = false;

  Future<void> _approve() async {
    final ok = await portalConfirm(
      context,
      tr(context, 'Approve this studio?', 'Idhinisha studio hii?'),
      message: tr(context, 'The applicant can sign in to the studio and start posting.',
          'Mwombaji ataweza kuingia studio na kuanza kupakia.'),
    );
    if (!ok || !mounted) return;
    await _put({'status': 'active'}, tr(context, 'Studio approved', 'Studio imeidhinishwa'));
  }

  Future<void> _reject() async {
    final reason = TextEditingController();
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(tr(c, 'Reject request', 'Kataa ombi')),
        content: TextField(
          controller: reason,
          maxLines: 4,
          maxLength: 500,
          autofocus: true,
          decoration: InputDecoration(
            hintText: tr(c, 'Reason the applicant will see', 'Sababu atakayoiona mwombaji'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => c.pop(false), child: Text(tr(c, 'Cancel', 'Ghairi'))),
          TextButton(
            onPressed: () => c.pop(true),
            child: Text(tr(c, 'Reject', 'Kataa'), style: const TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (go != true || !mounted) return;
    if (reason.text.trim().isEmpty) {
      portalToast(context, tr(context, 'Please give a reason.', 'Tafadhali weka sababu.'));
      return;
    }
    await _put({'status': 'rejected', 'rejection_reason': reason.text.trim()}, tr(context, 'Request rejected', 'Ombi limekataliwa'));
  }

  Future<void> _put(Json body, String done) async {
    setState(() => _busy = true);
    try {
      await PortalApi.of(context).put('/admin/companies/${widget.company['id']}', body: body);
      if (!mounted) return;
      portalToast(context, done);
      widget.onChanged();
    } catch (e) {
      if (mounted) portalError(context, e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = asMap(widget.app['samples_summary']);
    final ready = str(widget.app['review_status']) == 'ready_for_review';
    final text = Theme.of(context).textTheme;
    return AdminSection(
      title: tr(context, 'Request to post', 'Ombi la kupakia'),
      subtitle: summary.isEmpty
          ? null
          : tr(
              context,
              '${summary['valid'] ?? 0} of ${summary['required'] ?? 10} valid samples (${summary['uploaded'] ?? 0} uploaded).',
              'Sampuli halali ${summary['valid'] ?? 0} kati ya ${summary['required'] ?? 10} (${summary['uploaded'] ?? 0} zimepakiwa).',
            ),
      children: [
        if (!ready)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              tr(context, 'Approval unlocks once all sample videos are uploaded and valid.',
                  'Kuidhinisha kunawezekana baada ya sampuli zote kupakiwa na kuwa halali.'),
              style: text.bodySmall!.copyWith(color: AppColors.textDim),
            ),
          ),
        Row(children: [
          Expanded(
            child: PillButton(
              label: tr(context, 'Approve', 'Idhinisha'),
              icon: Icons.check_rounded,
              loading: _busy,
              height: 44,
              onPressed: ready ? _approve : null,
            ),
          ),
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
        ]),
      ],
    );
  }
}

/// Applicant identity, ID document and sample videos.
class _Application extends StatefulWidget {
  const _Application({required this.companyId, required this.app});
  final int companyId;
  final Json app;

  @override
  State<_Application> createState() => _ApplicationState();
}

class _ApplicationState extends State<_Application> {
  Future<Json>? _samples;

  @override
  void initState() {
    super.initState();
    _samples = _loadSamples();
  }

  Future<Json> _loadSamples() async => asMap(await PortalApi.of(context).data('/admin/companies/${widget.companyId}/samples'));

  String _dur(Object? s) {
    final n = (asNum(s) ?? 0).toInt();
    return '${n ~/ 60}:${(n % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final text = Theme.of(context).textTheme;
    return AdminSection(
      title: tr(context, 'Application', 'Maombi'),
      trailing: StatusPill(str(app['status'])),
      children: [
        InfoRow(tr(context, 'Full name', 'Jina kamili'), str(app['full_name'])),
        InfoRow(tr(context, 'ID type', 'Aina ya kitambulisho'), str(app['id_type']).replaceAll('_', ' ')),
        InfoRow(tr(context, 'ID number', 'Namba ya kitambulisho'), str(app['id_number']), mono: true, copy: true),
        InfoRow(tr(context, 'Phone', 'Simu'), str(app['phone']), copy: true),
        InfoRow(tr(context, 'Email', 'Barua pepe'), str(app['email']), copy: true),
        InfoRow(tr(context, 'Existing account', 'Akaunti iliyopo'), app['existing_user'] == true ? tr(context, 'Yes', 'Ndiyo') : tr(context, 'No', 'Hapana')),
        InfoRow(tr(context, 'Creator share', 'Mgao wa mtayarishaji'), app['creator_share_percent'] == null ? '' : '${app['creator_share_percent']}%'),
        InfoRow(tr(context, 'Guidelines accepted', 'Miongozo imekubaliwa'), fmtDate(app['guidelines_accepted_at'], time: true)),
        InfoRow(tr(context, 'Submitted', 'Imetumwa'), fmtDate(app['created_at'], time: true)),
        if (app['reviewed_at'] != null) InfoRow(tr(context, 'Reviewed', 'Imekaguliwa'), fmtDate(app['reviewed_at'], time: true)),
        if (str(app['rejection_reason']).isNotEmpty) InfoRow(tr(context, 'Rejection reason', 'Sababu ya kukataa'), str(app['rejection_reason'])),
        const SizedBox(height: 8),
        if (app['has_id_document'] == true)
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: () => showIdDocument(context, widget.companyId),
              icon: const Icon(Icons.badge_outlined),
              label: Text(tr(context, 'View ID document', 'Tazama kitambulisho')),
            ),
          ),
        const SizedBox(height: 12),
        Text(tr(context, 'Sample videos', 'Video za sampuli'), style: text.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        FutureBuilder<Json>(
          future: _samples,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator()));
            }
            if (snap.hasError) {
              return TextButton.icon(
                onPressed: () => setState(() => _samples = _loadSamples()),
                icon: const Icon(Icons.refresh_rounded),
                label: Text(tr(context, 'Could not load samples. Retry', 'Imeshindikana kupakia sampuli. Jaribu tena')),
              );
            }
            final samples = asList(snap.data!['samples']);
            if (samples.isEmpty) {
              return Text(tr(context, 'No samples uploaded.', 'Hakuna sampuli zilizopakiwa.'),
                  style: text.bodySmall!.copyWith(color: AppColors.textDim));
            }
            return Column(children: [
              for (final s in samples)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  leading: Icon(
                    s['valid'] == true ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                    color: s['valid'] == true ? StatusPill.colorFor('success') : AppColors.textDim,
                  ),
                  title: Text(str(s['title']).isEmpty ? '#${s['id']}' : str(s['title']), maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${_dur(s['duration_seconds'])} · ${StatusPill.labelFor(context, str(s['status']))}'
                      '${str(s['length_check']).isNotEmpty && str(s['length_check']) != 'ok' ? ' · ${str(s['length_check']).replaceAll('_', ' ')}' : ''}'),
                  trailing: str(s['playback_url']).isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.play_circle_outline_rounded, color: AppColors.primary),
                          onPressed: () => playSample(context, str(s['title']), str(s['playback_url'])),
                        ),
                  onTap: str(s['playback_url']).isEmpty ? null : () => playSample(context, str(s['title']), str(s['playback_url'])),
                ),
            ]);
          },
        ),
      ],
    );
  }
}
