import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/config.dart';
import '../../../core/theme.dart';
import '../../../widgets/buttons.dart';
import '../portal_kit.dart';
import 'admin_kit.dart';
import 'company_media.dart' show openExternal;

enum _Kind { text, number, email, url, phone, multiline, flag, secret, choice }

class _F {
  const _F(this.key, this.kind, {this.placeholder, this.options = const []});
  final String key;
  final _Kind kind;
  final String? placeholder;

  /// Values of a [_Kind.choice] field.
  final List<String> options;
}

const _unit = 'ca-app-pub-XXXXXXXXXXXXXXXX/NNNNNNNNNN';

const _general = [
  _F('platform_name', _Kind.text),
  _F('support_email', _Kind.email),
  _F('default_currency', _Kind.text),
  _F('coin_value_tzs', _Kind.number),
  _F('creator_revenue_share_percent', _Kind.number),
  _F('infra_monthly_budget_usd', _Kind.number),
];
const _social = [
  _F('social_facebook', _Kind.url),
  _F('social_youtube', _Kind.url),
  _F('social_tiktok', _Kind.url),
  _F('social_instagram', _Kind.url),
];
const _adsense = [
  _F('adsense_publisher_id', _Kind.text, placeholder: 'ca-pub-XXXXXXXXXXXXXXXX'),
  _F('adsense_slot_banner', _Kind.text, placeholder: 'NNNNNNNNNN'),
  _F('adsense_slot_article', _Kind.text, placeholder: 'NNNNNNNNNN'),
];
const _admob = [
  _F('admob_publisher_id', _Kind.text, placeholder: 'pub-XXXXXXXXXXXXXXXX'),
  _F('admob_android_rewarded_unit', _Kind.text, placeholder: _unit),
  _F('admob_android_interstitial_unit', _Kind.text, placeholder: _unit),
  _F('admob_ios_rewarded_unit', _Kind.text, placeholder: _unit),
  _F('admob_ios_interstitial_unit', _Kind.text, placeholder: _unit),
];
const _maxUnit = '16 hex characters, e.g. 1a2b3c4d5e6f7a8b';
const _appAds = [
  _F('app_ad_network', _Kind.choice, options: ['applovin', 'admob']),
  _F('applovin_sdk_key', _Kind.text, placeholder: 'AppLovin SDK key'),
  _F('applovin_android_rewarded_unit', _Kind.text, placeholder: _maxUnit),
  _F('applovin_android_interstitial_unit', _Kind.text, placeholder: _maxUnit),
  _F('applovin_ios_rewarded_unit', _Kind.text, placeholder: _maxUnit),
  _F('applovin_ios_interstitial_unit', _Kind.text, placeholder: _maxUnit),
  _F('applovin_event_key', _Kind.secret),
];
const _vast = [
  _F('vast_enabled', _Kind.flag),
  _F('vast_tag_url', _Kind.url, placeholder: 'https://.../vast.xml?cb=[CACHEBUSTER]'),
  _F('vast_skip_after', _Kind.number, placeholder: '5'),
];
const _webNetwork = [_F('web_ad_network', _Kind.choice, options: ['adsense', 'adsterra'])];
const _adsterra = [
  _F('adsterra_banner_code', _Kind.multiline, placeholder: '<script ...></script>'),
  _F('adsterra_native_code', _Kind.multiline, placeholder: '<script ...></script>'),
];
const _rewarded = [
  _F('ad_unlock_enabled', _Kind.flag),
  _F('ad_unlocks_per_day', _Kind.number, placeholder: '5'),
  _F('admob_ssv_required', _Kind.flag),
  _F('interstitial_every_episodes', _Kind.number, placeholder: '0'),
  _F('interstitial_min_minutes', _Kind.number, placeholder: '3'),
];
const _adsTxt = [_F('ads_txt_extra', _Kind.multiline, placeholder: 'example.com, 12345, DIRECT')];
const _contact = [
  _F('contact_phone', _Kind.phone, placeholder: '+255 7XX XXX XXX'),
  _F('contact_whatsapp', _Kind.phone, placeholder: '+255 7XX XXX XXX'),
  _F('contact_address', _Kind.text),
];

const _flags = {'ads_enabled', 'admob_ssv_required', 'ad_unlock_enabled', 'vast_enabled'};

/// MAX server-to-server rewarded callback (paste on each MAX rewarded ad unit).
const _applovinCallback =
    'https://api.afriva.co.tz/api/v1/ads/applovin/reward?user_id={USER_ID}&custom_data={CUSTOM_DATA}&event_id={EVENT_ID}&event_token={EVENT_TOKEN}&ad_unit={AD_UNIT_ID}';

bool _isOn(Object? v) => v == true || v == 1 || v == '1' || v == 'true';

/// Admin > Settings: general, social links, monetization (ads), contact.
class AdminSettingsScreen extends StatefulWidget {
  const AdminSettingsScreen({super.key});

  @override
  State<AdminSettingsScreen> createState() => _AdminSettingsScreenState();
}

class _AdminSettingsScreenState extends State<AdminSettingsScreen> {
  Key _key = UniqueKey();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(tr(context, 'Settings & ads', 'Mipangilio na matangazo'))),
      body: PortalLoader<Json>(
        key: _key,
        load: () async {
          final raw = await PortalApi.of(context).data('/admin/settings');
          if (raw is List) return {for (final r in asList(raw)) str(r['key']): r['value']};
          return asMap(raw);
        },
        builder: (context, data, _) => _SettingsForm(initial: data, onSaved: () => setState(() => _key = UniqueKey())),
      ),
    );
  }
}

class _SettingsForm extends StatefulWidget {
  const _SettingsForm({required this.initial, required this.onSaved});
  final Json initial;
  final VoidCallback onSaved;

  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> with AdminFormState {
  final _ctrl = <String, TextEditingController>{};
  final _bools = <String, bool>{};
  final _choices = <String, String>{};
  final _revealed = <String>{};

  static final _choiceFields = {for (final f in [..._appAds, ..._webNetwork]) if (f.kind == _Kind.choice) f.key: f};

  static final _sectioned = {
    for (final l in [_general, _social, _appAds, _vast, _webNetwork, _adsense, _adsterra, _admob, _rewarded, _adsTxt, _contact])
      ...l.map((f) => f.key),
    'ads_enabled',
  };

  late final List<String> _extra =
      widget.initial.keys.where((k) => !_sectioned.contains(k)).toList()..sort();

  @override
  void initState() {
    super.initState();
    for (final f in _choiceFields.values) {
      final v = str(widget.initial[f.key]);
      _choices[f.key] = f.options.contains(v) ? v : f.options.first;
    }
    for (final e in widget.initial.entries) {
      if (_choiceFields.containsKey(e.key)) continue;
      if (_flags.contains(e.key) || e.value is bool) {
        _bools[e.key] = _isOn(e.value);
      } else {
        _ctrl[e.key] = TextEditingController(text: e.value == null ? '' : '${e.value}')..addListener(_onChange);
      }
    }
    for (final k in _sectioned) {
      if (_choiceFields.containsKey(k)) continue;
      if (_flags.contains(k)) {
        _bools.putIfAbsent(k, () => false);
      } else {
        _ctrl.putIfAbsent(k, () => TextEditingController()..addListener(_onChange));
      }
    }
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final body = <String, dynamic>{};
    _ctrl.forEach((k, c) {
      final v = c.text.trim();
      if (k == 'coin_value_tzs' || k == 'creator_revenue_share_percent') {
        if (v.isNotEmpty) body[k] = num.tryParse(v) ?? v;
      } else if (k == 'infra_monthly_budget_usd') {
        body[k] = v.isEmpty ? null : (num.tryParse(v) ?? v);
      } else if (const {'ad_unlocks_per_day', 'interstitial_every_episodes', 'interstitial_min_minutes', 'vast_skip_after'}
          .contains(k)) {
        body[k] = v.isEmpty ? null : (int.tryParse(v) ?? v);
      } else {
        body[k] = v;
      }
    });
    _bools.forEach((k, v) => body[k] = _flags.contains(k) ? (v ? '1' : '0') : v);
    body.addAll(_choices);
    final api = PortalApi.of(context);
    final ok = await submit(() async => api.put('/admin/settings', body: body));
    if (ok && mounted) {
      portalToast(context, tr(context, 'Settings saved', 'Mipangilio imehifadhiwa'));
      widget.onSaved();
    }
  }

  String _label(BuildContext context, String k) => switch (k) {
        'platform_name' => tr(context, 'Platform name', 'Jina la jukwaa'),
        'support_email' => tr(context, 'Support email', 'Barua pepe ya msaada'),
        'default_currency' => tr(context, 'Default currency', 'Sarafu ya msingi'),
        'coin_value_tzs' => tr(context, 'Coin value (TZS)', 'Thamani ya sarafu (TZS)'),
        'creator_revenue_share_percent' => tr(context, 'Creator revenue share %', 'Asilimia ya mapato ya watayarishaji'),
        'infra_monthly_budget_usd' => tr(context, 'Monthly infrastructure budget (USD)', 'Bajeti ya miundombinu kwa mwezi (USD)'),
        'social_facebook' => 'Facebook',
        'social_youtube' => 'YouTube',
        'social_tiktok' => 'TikTok',
        'social_instagram' => 'Instagram',
        'ads_enabled' => tr(context, 'Ads enabled', 'Matangazo yamewashwa'),
        'adsense_publisher_id' => tr(context, 'AdSense publisher ID', 'Kitambulisho cha AdSense'),
        'adsense_slot_banner' => tr(context, 'AdSense banner slot', 'Nafasi ya bango la AdSense'),
        'adsense_slot_article' => tr(context, 'AdSense in-article slot', 'Nafasi ya AdSense ndani ya makala'),
        'admob_publisher_id' => tr(context, 'AdMob publisher ID', 'Kitambulisho cha AdMob'),
        'admob_android_rewarded_unit' => tr(context, 'Android rewarded unit', 'Kitengo cha zawadi Android'),
        'admob_android_interstitial_unit' => tr(context, 'Android interstitial unit', 'Kitengo cha interstitial Android'),
        'admob_ios_rewarded_unit' => tr(context, 'iOS rewarded unit', 'Kitengo cha zawadi iOS'),
        'admob_ios_interstitial_unit' => tr(context, 'iOS interstitial unit', 'Kitengo cha interstitial iOS'),
        'app_ad_network' => tr(context, 'App ad network', 'Mtandao wa matangazo wa app'),
        'applovin_sdk_key' => tr(context, 'AppLovin SDK key', 'Ufunguo wa SDK wa AppLovin'),
        'applovin_android_rewarded_unit' => tr(context, 'Android rewarded unit (MAX)', 'Kitengo cha zawadi Android (MAX)'),
        'applovin_android_interstitial_unit' => tr(context, 'Android interstitial unit (MAX)', 'Kitengo cha interstitial Android (MAX)'),
        'applovin_ios_rewarded_unit' => tr(context, 'iOS rewarded unit (MAX)', 'Kitengo cha zawadi iOS (MAX)'),
        'applovin_ios_interstitial_unit' => tr(context, 'iOS interstitial unit (MAX)', 'Kitengo cha interstitial iOS (MAX)'),
        'applovin_event_key' => tr(context, 'S2S event key (secret)', 'Ufunguo wa siri wa S2S'),
        'vast_enabled' => tr(context, 'Play a video ad before episodes', 'Onyesha tangazo la video kabla ya episode'),
        'vast_tag_url' => tr(context, 'VAST tag URL', 'URL ya VAST tag'),
        'vast_skip_after' => tr(context, 'Skip button after (seconds)', 'Kitufe cha kuruka baada ya (sekunde)'),
        'web_ad_network' => tr(context, 'Website ad network', 'Mtandao wa matangazo wa tovuti'),
        'adsterra_banner_code' => tr(context, 'Adsterra banner code', 'Msimbo wa bango la Adsterra'),
        'adsterra_native_code' => tr(context, 'Adsterra native code', 'Msimbo wa native wa Adsterra'),
        'ad_unlock_enabled' => tr(context, 'Unlock episodes by watching an ad', 'Fungua episode kwa kutazama tangazo'),
        'ad_unlocks_per_day' => tr(context, 'Ad unlocks per viewer per day', 'Ufunguaji kwa tangazo kwa siku'),
        'admob_ssv_required' => tr(context, 'Require server-side verification', 'Hitaji uthibitisho wa seva (SSV)'),
        'interstitial_every_episodes' => tr(context, 'Interstitial every N episodes (0 = never)', 'Interstitial kila episode N (0 = kamwe)'),
        'interstitial_min_minutes' => tr(context, 'Minimum minutes between interstitials', 'Dakika za chini kati ya interstitial'),
        'ads_txt_extra' => tr(context, 'Extra ads.txt lines', 'Mistari ya ziada ya ads.txt'),
        'contact_phone' => tr(context, 'Phone', 'Simu'),
        'contact_whatsapp' => 'WhatsApp',
        'contact_address' => tr(context, 'Address', 'Anwani'),
        _ => k.replaceAll('_', ' ').replaceFirstMapped(RegExp('^.'), (m) => m[0]!.toUpperCase()),
      };

  String? _hint(BuildContext context, String k) => switch (k) {
        'creator_revenue_share_percent' => tr(
            context,
            'Afriva keeps ${_platformShare()}%. Studios on the old default follow the new value.',
            'Afriva inabaki na ${_platformShare()}%. Studio zilizo kwenye kiwango cha zamani zitafuata kipya.'),
        'infra_monthly_budget_usd' => tr(context, 'Empty = use the server setting', 'Tupu = tumia mpangilio wa seva'),
        'coin_value_tzs' => tr(context, 'What one coin is worth in TZS', 'Thamani ya sarafu moja kwa TZS'),
        'ad_unlock_enabled' => tr(context, 'Viewers can unlock a locked episode with a rewarded ad.', 'Watazamaji wanaweza kufungua episode kwa tangazo la zawadi.'),
        'admob_ssv_required' => tr(context, 'Unlocks only count once Google confirms the ad on the server.', 'Ufunguaji unahesabiwa tu Google ikithibitisha tangazo kwenye seva.'),
        'app_ad_network' => tr(context, 'The app shows rewarded and interstitial ads through AppLovin MAX (Unity Ads is mediated by MAX). AdMob is no longer built into the app: choosing it turns app ads off.',
            'App inaonyesha matangazo ya zawadi na interstitial kupitia AppLovin MAX (Unity Ads kupitia MAX). AdMob haipo tena kwenye app: ukiichagua matangazo ya app yanazimwa.'),
        'applovin_sdk_key' => tr(context, 'MAX dashboard > Account > General > Keys. Empty = the ads SDK never starts.', 'MAX dashboard > Account > General > Keys. Tupu = SDK ya matangazo haianzi.'),
        'applovin_event_key' => tr(context, 'MAX dashboard > Account > Keys > Event Key. Verifies the reward callbacks.', 'MAX dashboard > Account > Keys > Event Key. Huthibitisha callback za zawadi.'),
        'vast_tag_url' => tr(context, 'Any VAST 2/3/4 tag (https). [CACHEBUSTER] is filled in by the app.', 'VAST tag yoyote (https). [CACHEBUSTER] hujazwa na app.'),
        'vast_skip_after' => tr(context, '0 = can skip right away. If the ad fails or takes over 6 s to start, the episode just plays.', '0 = kuruka mara moja. Tangazo likishindwa au likichelewa zaidi ya sekunde 6, episode inaanza.'),
        'vast_enabled' => tr(context, 'Once per episode per session, at most every 3rd video on For You, never for VIP.', 'Mara moja kwa episode kwa kipindi, angalau kila video ya 3 kwenye For You, kamwe kwa VIP.'),
        'adsterra_banner_code' => tr(context, 'Shown under the player on the website.', 'Huonyeshwa chini ya player kwenye tovuti.'),
        'adsterra_native_code' => tr(context, 'Shown in the episode list on the website.', 'Huonyeshwa kwenye orodha ya episode kwenye tovuti.'),
        'ads_txt_extra' => tr(context, 'Appended to ads.txt and app-ads.txt (other networks, OWNERDOMAIN=...).', 'Huongezwa kwenye ads.txt na app-ads.txt (mitandao mingine, OWNERDOMAIN=...).'),
        _ => null,
      };

  String _platformShare() {
    final v = num.tryParse(_ctrl['creator_revenue_share_percent']?.text ?? '') ?? 60;
    final p = ((100 - v) * 100).round() / 100;
    return p == p.roundToDouble() ? '${p.round()}' : '$p';
  }

  String _choiceLabel(BuildContext context, String v) => switch (v) {
        'applovin' => 'AppLovin MAX + Unity Ads',
        'admob' => tr(context, 'AdMob (off in the app)', 'AdMob (imezimwa kwenye app)'),
        'adsense' => 'Google AdSense',
        'adsterra' => 'Adsterra',
        _ => v,
      };

  Widget _field(BuildContext context, _F f) {
    if (f.kind == _Kind.choice) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        AdminDropdown<String>(
          label: _label(context, f.key),
          value: _choices[f.key],
          error: err(f.key),
          items: [for (final o in f.options) (o, _choiceLabel(context, o))],
          onChanged: (v) => setState(() => _choices[f.key] = v ?? f.options.first),
        ),
        if (_hint(context, f.key) case final h?)
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
            child: Text(h, style: Theme.of(context).textTheme.bodySmall!.copyWith(color: AppColors.textDim)),
          ),
      ]);
    }
    if (f.kind == _Kind.flag || _bools.containsKey(f.key)) {
      return AdminSwitch(
        label: _label(context, f.key),
        hint: _hint(context, f.key),
        error: err(f.key),
        value: _bools[f.key] ?? false,
        onChanged: (v) => setState(() => _bools[f.key] = v),
      );
    }
    final c = _ctrl[f.key] ??= TextEditingController()..addListener(_onChange);
    return AdminField(
      controller: c,
      label: _label(context, f.key),
      hint: f.placeholder,
      helper: _hint(context, f.key),
      error: err(f.key),
      maxLines: f.kind == _Kind.multiline ? 5 : 1,
      obscure: f.kind == _Kind.secret && !_revealed.contains(f.key),
      suffix: f.kind == _Kind.secret
          ? IconButton(
              tooltip: tr(context, 'Show / hide', 'Onyesha / ficha'),
              icon: Icon(_revealed.contains(f.key) ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _revealed.contains(f.key) ? _revealed.remove(f.key) : _revealed.add(f.key)),
            )
          : null,
      mono: f.placeholder != null && f.kind != _Kind.phone && f.kind != _Kind.number ||
          f.kind == _Kind.multiline ||
          f.kind == _Kind.secret,
      keyboard: switch (f.kind) {
        _Kind.number => const TextInputType.numberWithOptions(decimal: true),
        _Kind.email => TextInputType.emailAddress,
        _Kind.url => TextInputType.url,
        _Kind.phone => TextInputType.phone,
        _ => null,
      },
    );
  }

  Widget _group(BuildContext context, String title) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 0, 10),
        child: Text(title.toUpperCase(),
            style: Theme.of(context).textTheme.labelSmall!.copyWith(color: AppColors.textDim, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
      );

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final ssvUrl = '${AppConfig.apiUrl}/ads/admob/ssv';
    final site = 'https://afriva.co.tz';
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
      children: [
        AdminSection(title: tr(context, 'General', 'Jumla'), children: [for (final f in _general) _field(context, f)]),
        AdminSection(
          title: tr(context, 'Social links', 'Viungo vya mitandao'),
          subtitle: tr(context, 'Shown in the website footer; empty ones are hidden.', 'Huonyeshwa chini ya tovuti; vilivyo tupu hufichwa.'),
          children: [for (final f in _social) _field(context, f)],
        ),
        AdminSection(
          title: tr(context, 'Monetization', 'Mapato ya matangazo'),
          subtitle: tr(context, 'Empty IDs keep that ad type switched off.', 'Vitambulisho vilivyo tupu huzima aina hiyo ya tangazo.'),
          children: [
            _field(context, const _F('ads_enabled', _Kind.flag)),
            _group(context, tr(context, 'App ads — AppLovin MAX + Unity Ads', 'Matangazo ya app — AppLovin MAX + Unity Ads')),
            for (final f in _appAds) _field(context, f),
            Text(tr(context, 'S2S rewarded callback URL (set on each MAX rewarded ad unit)', 'URL ya callback ya S2S (weka kwenye kila kitengo cha zawadi cha MAX)'),
                style: text.labelMedium!.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            const _CopyRow(value: _applovinCallback),
            const SizedBox(height: 4),
            _group(context, tr(context, 'Rewarded & interstitial', 'Zawadi na interstitial')),
            for (final f in _rewarded) _field(context, f),
            _group(context, tr(context, 'Video pre-roll (VAST)', 'Tangazo la video kabla (VAST)')),
            for (final f in _vast) _field(context, f),
            _group(context, tr(context, 'Website ads — AdSense / Adsterra', 'Matangazo ya tovuti — AdSense / Adsterra')),
            for (final f in _webNetwork) _field(context, f),
            for (final f in _choices['web_ad_network'] == 'adsterra' ? _adsterra : _adsense) _field(context, f),
            _group(context, tr(context, 'AdMob (legacy, not used by the app)', 'AdMob (ya zamani, haitumiki kwenye app)')),
            for (final f in _admob) _field(context, f),
            Text(tr(context, 'AdMob SSV callback URL', 'URL ya SSV ya AdMob'),
                style: text.labelMedium!.copyWith(color: AppColors.textMuted, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            _CopyRow(value: ssvUrl),
            const SizedBox(height: 4),
            _group(context, 'ads.txt'),
            for (final f in _adsTxt) _field(context, f),
            for (final file in ['ads.txt', 'app-ads.txt'])
              TextButton.icon(
                style: TextButton.styleFrom(alignment: Alignment.centerLeft),
                onPressed: () => openExternal(context, '$site/$file'),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: Text('$site/$file'),
              ),
          ],
        ),
        AdminSection(
          title: tr(context, 'Contact page', 'Ukurasa wa mawasiliano'),
          subtitle: tr(context, 'Empty details are hidden on the website.', 'Taarifa zilizo tupu hufichwa kwenye tovuti.'),
          children: [for (final f in _contact) _field(context, f)],
        ),
        if (_extra.isNotEmpty)
          AdminSection(
            title: tr(context, 'Other', 'Mengineyo'),
            children: [for (final k in _extra) _field(context, _F(k, _Kind.text))],
          ),
        PillButton(label: tr(context, 'Save settings', 'Hifadhi mipangilio'), loading: busy, expand: true, onPressed: _save),
      ],
    );
  }
}

class _CopyRow extends StatelessWidget {
  const _CopyRow({required this.value});
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(color: AppColors.surface2, borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        Expanded(
          child: Text(value, maxLines: 3, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5)),
        ),
        TextButton(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: value));
            portalToast(context, tr(context, 'Copied', 'Imenakiliwa'));
          },
          child: Text(tr(context, 'Copy', 'Nakili')),
        ),
      ]),
    );
  }
}
