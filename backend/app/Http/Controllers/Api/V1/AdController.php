<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\AdReward;
use App\Models\Episode;
use App\Models\User;
use App\Services\AdMobVerifier;
use App\Services\AdUnlockService;
use App\Support\Ads;
use App\Support\CatalogCache;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;
use Illuminate\Http\Response;

class AdController extends Controller
{
    /** GET /ads/config: ad unit ids and pacing for the app, AdSense ids and ads.txt for the website. */
    public function config(): JsonResponse
    {
        return $this->ok(CatalogCache::remember('ads_config', fn () => Ads::publicConfig()));
    }

    /**
     * GET /ads/admob/ssv: AdMob server-side verification callback (paste this URL on each rewarded ad unit).
     * The app sets user_id = Afriva user id and custom_data = "episode:<id>". Valid callbacks always get 200
     * (AdMob retries anything else); the outcome is stored so the app's unlock call can report it.
     */
    public function admobSsv(Request $request, AdMobVerifier $verifier, AdUnlockService $unlocks): Response
    {
        if (! $verifier->verify((string) $request->server('QUERY_STRING', ''))) {
            return response('invalid signature', 400);
        }
        $transactionId = (string) $request->query('transaction_id', '');
        if ($transactionId === '' || AdReward::where('transaction_id', $transactionId)->exists()) {
            return response('ok');
        }

        $user = ctype_digit((string) $request->query('user_id')) ? User::find((int) $request->query('user_id')) : null;
        $episode = preg_match('/^episode:(\d+)$/', (string) $request->query('custom_data'), $m)
            ? Episode::with('drama')->find((int) $m[1]) : null;

        $outcome = $user && $episode && $episode->drama?->status === 'published'
            ? $unlocks->grant($user, $episode)
            : 'invalid';

        AdReward::firstOrCreate(['transaction_id' => $transactionId], [
            'user_id' => $user?->id,
            'episode_id' => $episode?->id,
            'ad_unit' => substr((string) $request->query('ad_unit'), 0, 64),
            'reward_item' => substr((string) $request->query('reward_item'), 0, 64),
            'reward_amount' => (int) $request->query('reward_amount', 0),
            'outcome' => $outcome,
        ]);

        return response('ok');
    }

    /**
     * GET ads/applovin/reward: AppLovin MAX server-to-server rewarded callback.
     * Configure in MAX → Rewarded ad unit → S2S callback URL:
     *   https://api.afriva.co.tz/api/v1/ads/applovin/reward?user_id={USER_ID}&custom_data={CUSTOM_DATA}&event_id={EVENT_ID}&event_token={EVENT_TOKEN}&ad_unit={AD_UNIT_ID}
     * MAX signs each call: event_token = sha256(event_id + event key); the event key is set in Admin → Settings.
     */
    public function applovinReward(Request $request, AdUnlockService $unlocks): Response
    {
        $key = (string) \App\Models\Setting::get('applovin_event_key');
        $eventId = (string) $request->query('event_id', '');
        $token = strtolower((string) $request->query('event_token', ''));
        if ($key === '' || $eventId === '' || ! hash_equals(hash('sha256', $eventId.$key), $token)) {
            return response('invalid signature', 400);
        }
        $transactionId = 'max:'.$eventId;
        if (AdReward::where('transaction_id', $transactionId)->exists()) {
            return response('ok');
        }

        $user = ctype_digit((string) $request->query('user_id')) ? User::find((int) $request->query('user_id')) : null;
        $episode = preg_match('/^episode:(\d+)$/', (string) $request->query('custom_data'), $m)
            ? Episode::with('drama')->find((int) $m[1]) : null;
        $outcome = $user && $episode && $episode->drama?->status === 'published' && $episode->isLive()
            ? $unlocks->grant($user, $episode)
            : 'invalid';

        AdReward::firstOrCreate(['transaction_id' => substr($transactionId, 0, 128)], [
            'user_id' => $user?->id,
            'episode_id' => $episode?->id,
            'ad_unit' => substr((string) $request->query('ad_unit'), 0, 64),
            'reward_item' => 'episode',
            'reward_amount' => 1,
            'outcome' => $outcome,
        ]);

        return response('ok');
    }
}
