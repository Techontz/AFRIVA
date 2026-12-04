import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme.dart';
import '../../../widgets/net_image.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';

/// Companies as (id, name) for pickers (first 100, by name).
Future<List<(int, String)>> loadCompanyOptions(BuildContext context) async {
  final (rows, _) = await PortalApi.of(context).page('/admin/companies', query: {'per_page': 100});
  return [for (final c in rows) ((asNum(c['id']) ?? 0).toInt(), str(c['name']))];
}

/// Admin > Users: search, role / status filters.
class AdminUsersScreen extends StatefulWidget {
  const AdminUsersScreen({super.key});

  @override
  State<AdminUsersScreen> createState() => _AdminUsersScreenState();
}

class _AdminUsersScreenState extends State<AdminUsersScreen> {
  final _list = PagedListController();
  String _q = '';
  String? _role;
  String? _status;
  int? _total;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_total == null
            ? tr(context, 'Users', 'Watumiaji')
            : '${tr(context, 'Users', 'Watumiaji')} (${fmtInt(_total)})'),
      ),
      body: PagedList(
        path: '/admin/users',
        controller: _list,
        query: {'search': _q, 'role': _role, 'status': _status},
        emptyIcon: Icons.people_outline,
        emptyTitle: tr(context, 'No users found', 'Hakuna watumiaji'),
        onMeta: (m) {
          final t = asNum(m['total'])?.toInt();
          if (t != _total && mounted) setState(() => _total = t);
        },
        header: Column(children: [
          AdminSearchField(
            hint: tr(context, 'Search name, email or phone', 'Tafuta jina, barua pepe au simu'),
            onChanged: (v) => setState(() => _q = v),
          ),
          FilterChips(
            value: _role,
            onChanged: (v) => setState(() => _role = v),
            options: [
              (null, tr(context, 'All roles', 'Majukumu yote')),
              ('viewer', tr(context, 'Viewers', 'Watazamaji')),
              ('company', tr(context, 'Studios', 'Studio')),
              ('super_admin', tr(context, 'Admins', 'Wasimamizi')),
            ],
          ),
          const SizedBox(height: 6),
          FilterChips(
            value: _status,
            onChanged: (v) => setState(() => _status = v),
            options: [
              (null, tr(context, 'Any status', 'Hali yoyote')),
              ('active', StatusPill.labelFor(context, 'active')),
              ('suspended', StatusPill.labelFor(context, 'suspended')),
              ('pending', StatusPill.labelFor(context, 'pending')),
              ('rejected', StatusPill.labelFor(context, 'rejected')),
            ],
          ),
          const SizedBox(height: 8),
        ]),
        itemBuilder: (context, u) => UserTile(
          user: u,
          onTap: () => context.push(
            '/portal/admin/users/${u['id']}',
            extra: (Json updated) => _list.replace(updated),
          ),
        ),
      ),
    );
  }
}

class UserAvatar extends StatelessWidget {
  const UserAvatar({super.key, required this.user, this.size = 44});
  final Json user;
  final double size;

  @override
  Widget build(BuildContext context) {
    final name = str(user['name']);
    final url = str(user['avatar_url']);
    return ClipOval(
      child: Container(
        width: size,
        height: size,
        color: AppColors.surface2,
        alignment: Alignment.center,
        child: url.isNotEmpty
            ? NetImage(url, width: size, height: size)
            : Text(name.isEmpty ? '?' : name[0].toUpperCase(),
                style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.textMuted, fontSize: size * 0.4)),
      ),
    );
  }
}

class UserTile extends StatelessWidget {
  const UserTile({super.key, required this.user, this.onTap});
  final Json user;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final company = asMap(user['company']);
    final contact = [str(user['email']), str(user['phone'])].where((s) => s.isNotEmpty).join(' · ');
    return AdminCard(
      onTap: onTap,
      child: Row(children: [
        UserAvatar(user: user),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(str(user['name']),
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall!.copyWith(fontWeight: FontWeight.w700)),
              ),
              if (user['is_vip'] == true) ...[
                const SizedBox(width: 6),
                const Icon(Icons.workspace_premium_rounded, size: 16, color: Color(0xFFF5A524)),
              ],
            ]),
            if (contact.isNotEmpty)
              Text(contact, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.bodySmall!.copyWith(color: AppColors.textMuted)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              StatusPill(str(user['role'])),
              StatusPill(str(user['status']).isEmpty ? 'active' : str(user['status'])),
              if (company.isNotEmpty)
                Text(str(company['name']), style: text.labelSmall!.copyWith(color: AppColors.textDim)),
            ]),
          ]),
        ),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.monetization_on_outlined, size: 14, color: Color(0xFFF5A524)),
            const SizedBox(width: 3),
            Text(fmtInt(asNum(user['coins'])), style: text.labelMedium!.copyWith(fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 4),
          Text(fmtDate(user['created_at']), style: text.labelSmall!.copyWith(color: AppColors.textDim)),
        ]),
      ]),
    );
  }
}
