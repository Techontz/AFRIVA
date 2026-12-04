import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';

String _usd(Object? n) {
  final v = asNum(n);
  if (v == null) return '-';
  return 'US\$ ${NumberFormat('#,##0.00', 'en').format(v)}';
}

String _bytes(Object? n) {
  final b = asNum(n);
  if (b == null) return '-';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = b.toDouble();
  var i = 0;
  while (v >= 1000 && i < units.length - 1) {
    v /= 1000;
    i++;
  }
  return '${v >= 100 || i == 0 ? v.round() : v.toStringAsFixed(1)} ${units[i]}';
}

String _pct(Object? n) {
  final v = asNum(n);
  return v == null ? '-' : '${(v * 10).round() / 10}%';
}

/// Admin > Infrastructure: read-only server health, provider usage and cost.
class AdminInfrastructureScreen extends StatefulWidget {
  const AdminInfrastructureScreen({super.key});

  @override
  State<AdminInfrastructureScreen> createState() => _AdminInfrastructureScreenState();
}

class _AdminInfrastructureScreenState extends State<AdminInfrastructureScreen> {
  Key _key = UniqueKey();
  bool _force = false;
  bool _refreshing = false;

  Future<Json> _load() async {
    final force = _force;
    _force = false;
    return asMap(await PortalApi.of(context).data('/admin/infrastructure', query: force ? {'refresh': 1} : null));
  }

  Future<void> _refresh() async {
    setState(() {
      _refreshing = true;
      _force = true;
      _key = UniqueKey();
    });
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (mounted) setState(() => _refreshing = false);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(tr(context, 'Infrastructure', 'Miundombinu')),
        actions: [
          IconButton(
            tooltip: tr(context, 'Refresh now', 'Onyesha upya sasa'),
            onPressed: _refreshing ? null : _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: PortalLoader<Json>(key: _key, load: _load, builder: (context, d, _) => _Body(data: d)),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.data});
  final Json data;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = asMap(data['sections']);
    final cost = asMap(data['cost']);
    final budget = asMap(data['budget']);
    final bunny = asMap(s['bunny']);
    final r2 = asMap(s['r2']);
    final hasBudget = asNum(budget['monthly_budget_usd']) != null && asNum(budget['monthly_budget_usd'])! > 0;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        Text(
          tr(
            context,
            'Generated ${fmtDate(data['generated_at'], time: true)} · cached for ${((asNum(data['cache_ttl_seconds']) ?? 0) / 60).round()} min',
            'Imetengenezwa ${fmtDate(data['generated_at'], time: true)} · huhifadhiwa kwa dakika ${((asNum(data['cache_ttl_seconds']) ?? 0) / 60).round()}',
          ),
          style: text.bodySmall!.copyWith(color: AppColors.textDim),
        ),
        const SizedBox(height: 10),
        StatGrid(children: [
          PortalStat(label: tr(context, 'Estimated monthly cost', 'Gharama ya mwezi (makadirio)'), value: _usd(cost['total_usd']), icon: Icons.account_balance_wallet_outlined),
          PortalStat(
            label: tr(context, 'Budget used', 'Bajeti iliyotumika'),
            value: hasBudget ? _pct(budget['percent']) : '-',
            icon: Icons.pie_chart_outline_rounded,
            color: (asNum(budget['percent']) ?? 0) >= 90 ? AppColors.primary : const Color(0xFF22C55E),
          ),
          PortalStat(
            label: tr(context, 'Videos', 'Video'),
            value: bunny['ok'] == true ? fmtInt(asNum(asMap(bunny['data'])['video_count'])) : '-',
            icon: Icons.movie_outlined,
          ),
          PortalStat(
            label: tr(context, 'Storage', 'Hifadhi'),
            value: r2['ok'] == true ? _bytes(asMap(r2['data'])['storage_bytes']) : '-',
            icon: Icons.layers_outlined,
          ),
        ]),
        const SizedBox(height: 12),
        AdminSection(
          title: tr(context, 'Monthly cost', 'Gharama ya mwezi'),
          subtitle: cost['complete'] == false
              ? tr(context, 'Some providers are not connected, so the total is incomplete.', 'Baadhi ya watoa huduma hawajaunganishwa, jumla si kamili.')
              : null,
          children: [
            for (final l in asList(cost['lines']))
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(str(l['label']), style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600)),
                      Text(str(l['basis']).replaceAll('_', ' '), style: text.labelSmall!.copyWith(color: AppColors.textDim)),
                      if (l['amount_usd'] != null) ...[const SizedBox(height: 4), _TagPill(str(l['tag']))],
                    ]),
                  ),
                  Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Text(_usd(l['amount_usd']), style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w700)),
                    if (l['billed_to_date_usd'] != null)
                      Text('${tr(context, 'billed', 'imetozwa')} ${_usd(l['billed_to_date_usd'])}',
                          style: text.labelSmall!.copyWith(color: AppColors.textDim)),
                  ]),
                ]),
              ),
            const Divider(height: 20),
            Row(children: [
              Expanded(child: Text(tr(context, 'Total', 'Jumla'), style: text.titleSmall!.copyWith(fontWeight: FontWeight.w800))),
              Text(_usd(cost['total_usd']), style: text.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
            ]),
          ],
        ),
        AdminSection(
          title: tr(context, 'Budget', 'Bajeti'),
          children: [
            if (!hasBudget) ...[
              Text(tr(context, 'No monthly budget set.', 'Hakuna bajeti ya mwezi iliyowekwa.'), style: text.bodySmall!.copyWith(color: AppColors.textMuted)),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  onPressed: () => context.push('/portal/admin/settings'),
                  child: Text(tr(context, 'Set a budget', 'Weka bajeti')),
                ),
              ),
            ] else ...[
              Text(
                tr(context, '${_pct(budget['percent'])} of ${_usd(budget['monthly_budget_usd'])} used',
                    '${_pct(budget['percent'])} ya ${_usd(budget['monthly_budget_usd'])} imetumika'),
                style: text.bodyMedium!.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 8),
              _Meter(percent: asNum(budget['percent'])),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, children: [
                for (final th in asList(budget['thresholds']))
                  StatusPill(
                    th['reached'] == true ? 'pending' : 'none',
                    label: '${th['percent']}%${th['alert_sent'] == true ? ' ✓' : ''}',
                  ),
              ]),
              if (budget['alert_email_configured'] == false) ...[
                const SizedBox(height: 8),
                Text(tr(context, 'No alert email configured on the server.', 'Hakuna barua pepe ya tahadhari kwenye seva.'),
                    style: text.bodySmall!.copyWith(color: AppColors.textDim)),
              ],
            ],
          ],
        ),
        _SectionCard(title: tr(context, 'Server', 'Seva'), icon: Icons.dns_outlined, section: asMap(s['server']), tag: 'live_usage', rows: (d) => [
              InfoRow(tr(context, 'Load (1/5/15 min)', 'Mzigo (dk 1/5/15)'),
                  d['load'] is List ? '${(d['load'] as List).join(' / ')}${d['cpu_cores'] != null ? ' · ${d['cpu_cores']} cores' : ''}' : '-'),
              if (d['load_percent'] != null) _Meter(percent: asNum(d['load_percent'])),
              InfoRow(
                tr(context, 'Memory', 'Kumbukumbu'),
                d['memory_total_bytes'] == null
                    ? '-'
                    : '${_bytes((asNum(d['memory_total_bytes']) ?? 0) - (asNum(d['memory_available_bytes']) ?? 0))} / ${_bytes(d['memory_total_bytes'])}',
              ),
              if (d['memory_used_percent'] != null) _Meter(percent: asNum(d['memory_used_percent'])),
              InfoRow(
                tr(context, 'Disk', 'Diski'),
                d['disk_total_bytes'] == null
                    ? '-'
                    : '${_bytes((asNum(d['disk_total_bytes']) ?? 0) - (asNum(d['disk_free_bytes']) ?? 0))} / ${_bytes(d['disk_total_bytes'])}',
              ),
              if (d['disk_used_percent'] != null) _Meter(percent: asNum(d['disk_used_percent'])),
              InfoRow('PHP', str(d['php_version'])),
            ]),
        _SectionCard(title: tr(context, 'Server plan (Hetzner)', 'Mpango wa seva (Hetzner)'), icon: Icons.business_outlined, section: asMap(s['hetzner']), tag: 'estimate', rows: (d) => [
              InfoRow(tr(context, 'Name', 'Jina'), str(d['name'])),
              InfoRow(tr(context, 'Status', 'Hali'), str(d['status'])),
              InfoRow(tr(context, 'Type', 'Aina'), str(d['server_type'])),
              InfoRow(tr(context, 'Size', 'Ukubwa'), '${d['cores'] ?? '-'} vCPU · ${d['memory_gb'] ?? '-'} GB RAM · ${d['disk_gb'] ?? '-'} GB'),
              InfoRow(tr(context, 'Location', 'Mahali'), str(d['location'])),
              InfoRow(tr(context, 'Backups', 'Nakala rudufu'),
                  d['backups_enabled'] == true ? '${tr(context, 'On', 'Zimewashwa')} (+${d['backup_percent'] ?? 0}%)' : tr(context, 'Off', 'Zimezimwa')),
              InfoRow(tr(context, 'Price / month', 'Bei / mwezi'), d['price_monthly_gross_eur'] == null ? '-' : '€ ${d['price_monthly_gross_eur']}'),
            ]),
        _SectionCard(title: tr(context, 'Database', 'Hifadhidata'), icon: Icons.storage_rounded, section: asMap(s['database']), tag: 'live_usage', rows: (d) {
          final redis = asMap(d['redis']);
          return [
            InfoRow(tr(context, 'Driver', 'Aina'), str(d['driver'])),
            InfoRow(tr(context, 'Size', 'Ukubwa'), _bytes(d['size_bytes'])),
            InfoRow(tr(context, 'Tables', 'Majedwali'), str(d['tables'])),
            InfoRow(
              'Redis',
              redis['in_use'] != true
                  ? tr(context, 'Not used', 'Haitumiki')
                  : redis['ok'] == false
                      ? tr(context, 'Unreachable', 'Haipatikani')
                      : '${_bytes(redis['used_memory_bytes'])}${redis['max_memory_bytes'] != null ? ' / ${_bytes(redis['max_memory_bytes'])}' : ''}',
            ),
          ];
        }),
        _SectionCard(title: tr(context, 'App health', 'Afya ya programu'), icon: Icons.monitor_heart_outlined, section: asMap(s['app']), rows: (d) => [
              InfoRow(tr(context, 'Episodes with video', 'Episode zenye video'), fmtInt(asNum(d['episodes_with_video']))),
              InfoRow(tr(context, 'Processing', 'Zinachakatwa'), fmtInt(asNum(d['episodes_processing']))),
              InfoRow(tr(context, 'Failed', 'Zimeshindikana'), fmtInt(asNum(d['episodes_failed']))),
              InfoRow(tr(context, 'Stuck', 'Zimekwama'), fmtInt(asNum(d['episodes_stuck']))),
              InfoRow(tr(context, 'Samples processing / failed', 'Sampuli zinachakatwa / zimeshindikana'),
                  '${fmtInt(asNum(d['samples_processing']))} / ${fmtInt(asNum(d['samples_failed']))}'),
              InfoRow(tr(context, 'Failed jobs', 'Kazi zilizoshindikana'), d['failed_jobs'] == null ? '-' : fmtInt(asNum(d['failed_jobs']))),
            ]),
        _SectionCard(title: tr(context, 'Video (Bunny Stream)', 'Video (Bunny Stream)'), icon: Icons.movie_outlined, section: bunny, tag: 'live_usage', rows: (d) {
          final billing = asMap(d['billing']);
          return [
            InfoRow(tr(context, 'Videos', 'Video'), fmtInt(asNum(d['video_count']))),
            InfoRow(tr(context, 'Storage', 'Hifadhi'), _bytes(d['storage_bytes'])),
            if (d.containsKey('bandwidth_month_bytes')) InfoRow(tr(context, 'Bandwidth this month', 'Data mwezi huu'), _bytes(d['bandwidth_month_bytes'])),
            if (d.containsKey('requests_month')) InfoRow(tr(context, 'Requests this month', 'Maombi mwezi huu'), d['requests_month'] == null ? '-' : fmtInt(asNum(d['requests_month']))),
            if (d.containsKey('cache_hit_rate')) InfoRow(tr(context, 'Cache hit rate', 'Kiwango cha cache'), _pct(d['cache_hit_rate'])),
            if (billing.isNotEmpty) ...[
              InfoRow(tr(context, 'Charges this month', 'Gharama mwezi huu'), _usd(billing['this_month_charges'])),
              InfoRow(tr(context, 'Account balance', 'Salio la akaunti'), _usd(billing['balance'])),
            ],
            if (d['account_connected'] == false)
              Text(tr(context, 'Account API key not set: billing and bandwidth are hidden.', 'Ufunguo wa akaunti haujawekwa: gharama na data zimefichwa.'),
                  style: Theme.of(context).textTheme.bodySmall!.copyWith(color: AppColors.textDim)),
            _PartialNote(errors: asMap(d['partial_errors'])),
          ];
        }),
        _SectionCard(title: tr(context, 'File storage (R2)', 'Hifadhi ya faili (R2)'), icon: Icons.layers_outlined, section: r2, tag: 'live_usage', rows: (d) => [
              InfoRow(tr(context, 'Total', 'Jumla'), '${_bytes(d['storage_bytes'])} · ${fmtInt(asNum(d['object_count']))} ${tr(context, 'objects', 'vitu')}'),
              for (final b in asList(d['buckets']))
                InfoRow(str(b['name']), '${_bytes(b['storage_bytes'])} · ${fmtInt(asNum(b['object_count']))}', mono: true),
              InfoRow(tr(context, 'Class A ops (month)', 'Operesheni Class A (mwezi)'), d['class_a_month'] == null ? '-' : fmtInt(asNum(d['class_a_month']))),
              InfoRow(tr(context, 'Class B ops (month)', 'Operesheni Class B (mwezi)'), d['class_b_month'] == null ? '-' : fmtInt(asNum(d['class_b_month']))),
              _PartialNote(errors: asMap(d['partial_errors'])),
            ]),
      ],
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.icon, required this.section, required this.rows, this.tag});
  final String title;
  final IconData icon;
  final Json section;
  final String? tag;
  final List<Widget> Function(Json data) rows;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final configured = section['configured'] != false;
    final ok = section['ok'] == true && section['data'] != null;
    final List<Widget> body;
    if (section.isEmpty) {
      body = [Text('-', style: text.bodySmall)];
    } else if (!configured) {
      body = [
        Align(alignment: Alignment.centerLeft, child: StatusPill('none', label: tr(context, 'Not connected', 'Haijaunganishwa'))),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final v in (section['env'] is List ? section['env'] as List : const []))
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(6)),
              child: Text('$v', style: const TextStyle(fontFamily: 'monospace', fontSize: 12)),
            ),
        ]),
      ];
    } else if (!ok) {
      body = [
        Text(tr(context, 'Unavailable: ${section['error'] ?? '-'}', 'Haipatikani: ${section['error'] ?? '-'}'),
            style: text.bodySmall!.copyWith(color: AppColors.danger)),
      ];
    } else {
      body = rows(asMap(section['data']));
    }
    return AdminSection(
      title: title,
      trailing: configured && ok && tag != null ? _TagPill(tag!) : Icon(icon, size: 18, color: AppColors.textDim),
      children: [
        ...body,
        if (configured && section['as_of'] != null) ...[
          const SizedBox(height: 8),
          Text(
            '${str(section['source'])} · ${fmtDate(section['as_of'], time: true)}',
            style: text.labelSmall!.copyWith(color: AppColors.textDim),
          ),
        ],
      ],
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill(this.tag);
  final String tag;

  @override
  Widget build(BuildContext context) => switch (tag) {
        'live_usage' => StatusPill('active', label: tr(context, 'Live usage', 'Matumizi halisi')),
        'estimate' => StatusPill('company', label: tr(context, 'Estimate', 'Makadirio')),
        'billed' => StatusPill('super_admin', label: tr(context, 'Billed', 'Imetozwa')),
        _ => StatusPill(tag),
      };
}

class _Meter extends StatelessWidget {
  const _Meter({required this.percent});
  final num? percent;

  @override
  Widget build(BuildContext context) {
    final p = ((percent ?? 0).clamp(0, 100)) / 100;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: p.toDouble(),
          minHeight: 6,
          backgroundColor: AppColors.surface2,
          color: p >= 0.9 ? AppColors.danger : const Color(0xFF22C55E),
        ),
      ),
    );
  }
}

class _PartialNote extends StatelessWidget {
  const _PartialNote({required this.errors});
  final Json errors;

  @override
  Widget build(BuildContext context) {
    if (errors.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Text(
        tr(context, 'Partly unavailable: ', 'Sehemu haipatikani: ') + errors.entries.map((e) => '${e.key} (${e.value})').join(', '),
        style: Theme.of(context).textTheme.bodySmall!.copyWith(color: AppColors.textDim),
      ),
    );
  }
}
