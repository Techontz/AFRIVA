<?php

namespace App\Support;

use App\Models\EpisodeUnlock;
use App\Models\Setting;
use App\Models\User;

/**
 * Ad configuration (AdMob in the app, AdSense on the website) read from the admin settings, so ids can be
 * changed without a new app release. Ad units without an id stay switched off.
 */
class Ads
{
    /** Google's certification authority id, the fourth field of every google.com ads.txt line. */
    public const GOOGLE_CERT_ID = 'f08c47fec0942fa0';

    public static function enabled(): bool
    {
        return Setting::get('ads_enabled') === '1';
    }

    public static function flag(string $key): bool
    {
        return Setting::get($key) === '1';
    }

    public static function int(string $key): int
    {
        return max(0, (int) Setting::get($key));
    }

    /** "pub-123…" from "ca-app-pub-123…", "ca-pub-123…" or "pub-123…"; "" when unset. */
    public static function publisherId(string $value): string
    {
        return preg_match('/pub-\d+/', $value, $m) ? $m[0] : '';
    }

    public static function rewardedUnlockEnabled(): bool
    {
        return self::enabled() && self::flag('ad_unlock_enabled') && self::int('ad_unlocks_per_day') > 0;
    }

    /** Rewarded unlocks the user already used today (app timezone). */
    public static function unlocksToday(User $user): int
    {
        return EpisodeUnlock::where('user_id', $user->id)->where('method', 'ad')
            ->where('created_at', '>=', now()->startOfDay())->count();
    }

    /** @return array{available: bool, remaining_today: int, per_day: int} for the 402 "episode_locked" payload. */
    public static function unlockOffer(?User $user): array
    {
        $perDay = self::int('ad_unlocks_per_day');
        if (! $user || ! self::rewardedUnlockEnabled()) {
            return ['available' => false, 'remaining_today' => 0, 'per_day' => $perDay];
        }
        $remaining = max(0, $perDay - self::unlocksToday($user));

        return ['available' => $remaining > 0, 'remaining_today' => $remaining, 'per_day' => $perDay];
    }

    /** ads.txt body for one Google publisher id plus the admin's extra lines. */
    public static function adsTxt(string $publisherSetting): string
    {
        $lines = [];
        if ($pub = self::publisherId((string) Setting::get($publisherSetting))) {
            $lines[] = 'google.com, '.$pub.', DIRECT, '.self::GOOGLE_CERT_ID;
        }
        foreach (preg_split('/\R/', (string) Setting::get('ads_txt_extra')) as $line) {
            if (($line = trim($line)) !== '') {
                $lines[] = $line;
            }
        }

        return $lines ? implode("\n", $lines)."\n" : '';
    }

    /** Public config for the app and the website (GET /ads/config). Cached with the catalogue. */
    public static function publicConfig(): array
    {
        $enabled = self::enabled();
        $id = fn (string $key) => $enabled ? (string) Setting::get($key) : '';
        $adsense = self::publisherId((string) Setting::get('adsense_publisher_id'));

        return [
            'enabled' => $enabled,
            'admob' => [
                'android' => ['rewarded' => $id('admob_android_rewarded_unit'), 'interstitial' => $id('admob_android_interstitial_unit')],
                'ios' => ['rewarded' => $id('admob_ios_rewarded_unit'), 'interstitial' => $id('admob_ios_interstitial_unit')],
            ],
            'rewarded_unlock' => ['enabled' => self::rewardedUnlockEnabled(), 'per_day' => self::int('ad_unlocks_per_day')],
            'interstitial' => [
                'every_episodes' => $enabled ? self::int('interstitial_every_episodes') : 0,
                'min_minutes' => self::int('interstitial_min_minutes'),
            ],
            'adsense' => [
                'client' => $enabled && $adsense ? 'ca-'.$adsense : '',
                'slots' => ['banner' => $id('adsense_slot_banner'), 'article' => $id('adsense_slot_article')],
            ],
            'app_network' => (string) Setting::get('app_ad_network') === 'admob' ? 'admob' : 'applovin',
            'applovin' => [
                'sdk_key' => $id('applovin_sdk_key'),
                'android' => ['rewarded' => $id('applovin_android_rewarded_unit'), 'interstitial' => $id('applovin_android_interstitial_unit')],
                'ios' => ['rewarded' => $id('applovin_ios_rewarded_unit'), 'interstitial' => $id('applovin_ios_interstitial_unit')],
            ],
            'vast' => [
                'enabled' => $enabled && self::flag('vast_enabled') && filled(Setting::get('vast_tag_url')),
                'tag_url' => $enabled && self::flag('vast_enabled') ? (string) Setting::get('vast_tag_url') : '',
                'skip_after' => self::int('vast_skip_after'),
            ],
            'web' => [
                'network' => (string) Setting::get('web_ad_network') === 'adsterra' ? 'adsterra' : 'adsense',
                'adsterra' => ['banner' => $id('adsterra_banner_code'), 'native' => $id('adsterra_native_code')],
            ],
            // ads.txt files stay published even while ads are paused, so the sellers stay authorised.
            'ads_txt' => self::adsTxt('adsense_publisher_id'),
            'app_ads_txt' => self::adsTxt('admob_publisher_id'),
        ];
    }
}
