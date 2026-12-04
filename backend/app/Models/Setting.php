<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

class Setting extends Model
{
    protected $fillable = ['key', 'value'];

    public const DEFAULTS = [
        'platform_name' => 'Afriva',
        'support_email' => 'support@afriva.co.tz',
        'default_currency' => 'TZS',
        'coin_value_tzs' => '10',
        // Share of content revenue paid to creators/studios (Afriva keeps the rest). Shown in the creator guidelines.
        'creator_revenue_share_percent' => '60',
        // Public profile links shown in the website footer; empty ones are hidden.
        'social_facebook' => '',
        'social_youtube' => '',
        'social_tiktok' => '',
        'social_instagram' => '',
        // Monthly infrastructure budget in USD for the admin Infrastructure page and budget emails (empty = env).
        'infra_monthly_budget_usd' => '',
        // Contact page details (empty ones are hidden on the website).
        'contact_phone' => '',
        'contact_whatsapp' => '',
        'contact_address' => '',
        // ---- Monetization (see App\Support\Ads). Empty ids keep that ad type switched off. ----
        'ads_enabled' => '1',
        'admob_publisher_id' => '',
        'admob_android_rewarded_unit' => '',
        'admob_android_interstitial_unit' => '',
        'admob_ios_rewarded_unit' => '',
        'admob_ios_interstitial_unit' => '',
        // Rewarded unlocks only count once Google's server-side verification callback confirms the ad.
        'admob_ssv_required' => '1',
        'ad_unlock_enabled' => '1',
        'ad_unlocks_per_day' => '5',
        // An interstitial at most every N episode changes (0 = never) and never twice within M minutes.
        'interstitial_every_episodes' => '4',
        'interstitial_min_minutes' => '5',
        'adsense_publisher_id' => '',
        'adsense_slot_banner' => '',
        'adsense_slot_article' => '',
        // Extra lines appended to both ads.txt and app-ads.txt (other ad networks, OWNERDOMAIN=, ...).
        'ads_txt_extra' => '',
        // ---- App ads: AppLovin MAX (mediating Unity Ads and others) or AdMob ----
        'app_ad_network' => 'applovin',
        'applovin_sdk_key' => '',
        'applovin_android_rewarded_unit' => '',
        'applovin_android_interstitial_unit' => '',
        'applovin_ios_rewarded_unit' => '',
        'applovin_ios_interstitial_unit' => '',
        // Secret "event key" from MAX's S2S rewarded callback settings; never sent to clients.
        'applovin_event_key' => '',
        // ---- Video pre-roll (VAST) before episodes, in the app and on the website ----
        'vast_enabled' => '0',
        'vast_tag_url' => '',
        'vast_skip_after' => '5',
        // ---- Website ad network: AdSense or Adsterra (two slots: under the player, native in the episode list) ----
        'web_ad_network' => 'adsense',
        'adsterra_banner_code' => '',
        'adsterra_native_code' => '',
    ];

    /** Settings the public ads config must never expose. */
    public const SECRET_KEYS = ['applovin_event_key'];

    /** Settings stored as "1"/"0". */
    public const FLAG_KEYS = ['ads_enabled', 'admob_ssv_required', 'ad_unlock_enabled', 'vast_enabled'];

    /** Internal state rows that the admin settings form never shows or edits. */
    public const HIDDEN_KEYS = ['infra_budget_alerts'];

    public const SOCIAL_KEYS = ['social_facebook', 'social_youtube', 'social_tiktok', 'social_instagram'];

    public static function get(string $key, mixed $default = null): mixed
    {
        $value = static::where('key', $key)->value('value');

        return $value ?? ($default ?? (self::DEFAULTS[$key] ?? null));
    }

    public static function put(string $key, mixed $value): void
    {
        static::updateOrCreate(['key' => $key], ['value' => is_scalar($value) || $value === null ? $value : json_encode($value)]);
    }

    /** Creator share 0..100 from the admin setting (default 60). */
    public static function creatorShare(): float
    {
        $v = (float) static::get('creator_revenue_share_percent');

        return round(max(0, min(100, $v)), 2);
    }

    /** @return array{creator_percent: float, platform_percent: float} */
    public static function revenueSplit(): array
    {
        $creator = static::creatorShare();

        return ['creator_percent' => $creator, 'platform_percent' => round(100 - $creator, 2)];
    }

    /** @return array<string,mixed> */
    public static function allAsArray(): array
    {
        return array_diff_key(array_merge(self::DEFAULTS, static::pluck('value', 'key')->all()), array_flip(self::HIDDEN_KEYS));
    }
}
