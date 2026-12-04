import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/net_image.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';
import 'company_form.dart';

/// Admin > Companies: studios and requests to post (pending first).
class AdminCompaniesScreen extends StatefulWidget {
  const AdminCompaniesScreen({super.key});

  @override
  State<AdminCompaniesScreen> createState() => _AdminCompaniesScreenState();
}

class _AdminCompaniesScreenState extends State<AdminCompaniesScreen> {
  final _list = PagedListController();
  String _q = '';
  String? _status;

  Future<void> _create() async {
    final created = await showCompanyForm(context);
    if (created != null) _list.reload();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Companies', 'Makampuni'))),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
        onPressed: _create,
        icon: const Icon(Icons.add_rounded),
        label: Text(tr(context, 'New company', 'Kampuni mpya')),
      ),
      body: PagedList(
        path: '/admin/companies',
        controller: _list,
        perPage: 30,
        query: {'q': _q, 'status': _status},
        emptyIcon: Icons.business_outlined,
        emptyTitle: tr(context, 'No companies found', 'Hakuna kampuni'),
        header: Column(children: [
          AdminSearchField(
            hint: tr(context, 'Search name or email', 'Tafuta jina au barua pepe'),
            onChanged: (v) => setState(() => _q = v),
          ),
          FilterChips(
            value: _status,
            onChanged: (v) => setState(() => _status = v),
            options: [
              (null, tr(context, 'All', 'Zote')),
              ('pending', tr(context, 'Requests', 'Maombi')),
              ('active', StatusPill.labelFor(context, 'active')),
              ('suspended', StatusPill.labelFor(context, 'suspended')),
              ('rejected', StatusPill.labelFor(context, 'rejected')),
            ],
          ),
          const SizedBox(height: 8),
        ]),
        itemBuilder: (context, c) => _CompanyTile(
          company: c,
          onTap: () async {
            await context.push('/portal/admin/companies/${c['id']}');
            _list.reload();
          },
        ),
      ),
    );
  }
}

class _CompanyTile extends StatelessWidget {
  const _CompanyTile({required this.company, required this.onTap});
  final Json company;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final app = asMap(company['application']);
    final status = str(company['status']);
    final review = str(app['review_status']);
    return AdminCard(
      onTap: onTap,
      child: Row(
        children: [
          CompanyLogo(url: str(company['logo_url']), name: str(company['name'])),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(str(company['name']),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(
                  str(company['email']).isEmpty ? str(asMap(company['owner'])['email']) : str(company['email']),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodySmall!.copyWith(color: AppColors.textMuted),
                ),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  StatusPill(status),
                  if (status == 'pending' && review.isNotEmpty) StatusPill(review),
                  Text(
                    '${fmtInt(asNum(company['dramas_count']))} ${tr(context, 'dramas', 'tamthilia')} · '
                    '${fmtInt(asNum(company['total_views']))} ${tr(context, 'views', 'mitazamo')}',
                    style: text.labelSmall!.copyWith(color: AppColors.textDim),
                  ),
                ]),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(money(asNum(company['total_earnings'])), style: text.labelMedium!.copyWith(fontWeight: FontWeight.w700)),
            Text('${asNum(company['revenue_share_percent']) ?? 0}%', style: text.labelSmall!.copyWith(color: AppColors.textDim)),
          ]),
        ],
      ),
    );
  }
}

/// Square logo with an initials fallback.
class CompanyLogo extends StatelessWidget {
  const CompanyLogo({super.key, required this.url, required this.name, this.size = 46});
  final String url;
  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: size,
        height: size,
        color: AppColors.surface2,
        alignment: Alignment.center,
        child: url.isNotEmpty
            ? NetImage(url, width: size, height: size, fit: BoxFit.cover)
            : Text(
                name.isEmpty ? '?' : name.substring(0, name.length >= 2 ? 2 : 1).toUpperCase(),
                style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.textMuted),
              ),
      ),
    );
  }
}
