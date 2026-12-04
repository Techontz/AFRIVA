<?php

namespace App\Http\Controllers\Api\V1;

use App\Exceptions\ApiException;
use App\Http\Controllers\Controller;
use App\Http\Requests\ProgressRequest;
use App\Http\Requests\UnlockEpisodeRequest;
use App\Http\Resources\EpisodeResource;
use App\Models\AdReward;
use App\Models\Drama;
use App\Models\Episode;
use App\Models\EpisodeUnlock;
use App\Models\EpisodeView;
use App\Models\User;
use App\Models\WatchHistory;
use App\Services\AdUnlockService;
use App\Services\BunnyStream;
use App\Services\EarningsService;
use App\Services\EpisodeAccessService;
use App\Support\Ads;
use App\Support\Viewer;
use Illuminate\Http\JsonResponse;
use Illuminate\Support\Facades\DB;

class EpisodeController extends Controller
{
    public function __construct(
        protected EpisodeAccessService $access,
        protected EarningsService $earnings,
        protected BunnyStream $bunny,
    ) {}

    protected function findEpisode(int $id, string $with = 'drama.company'): Episode
    {
        $episode = Episode::with($with)->findOrFail($id);
        if ($episode->drama->status !== 'published' || ! $episode->isLive()) {
            $user = Viewer::user();
            $canPreview = $user && ($user->isSuperAdmin() || ($user->isCompany() && $user->company_id === $episode->drama->company_id));
            if (! $canPreview) {
                throw new ApiException(__('api.not_found'), 'not_found', 404);
            }
        }

        return $episode;
    }

    /**
     * GET /episodes/{id}/play (auth optional).
     * With ?prefetch=1 (the app loading the next episode ahead of time) no view is recorded;
     * the app reports the view with POST /episodes/{id}/view once the viewer really watches it.
     */
    public function play(int $id): JsonResponse
    {
        // Playback never needs the company, so skip that eager load on the hottest endpoint.
        $episode = $this->findEpisode($id, 'drama');
        $drama = $episode->drama;
        $user = Viewer::user();

        if (! $this->access->canWatch($user, $episode)) {
            $pack = $user?->activeEpisodePack();
            throw new ApiException(
                $user ? __('api.episode_locked') : __('api.episode_locked_guest'),
                'episode_locked',
                402,
                ['unlock' => [
                    'episode_id' => $episode->id,
                    'coins_required' => (int) $drama->coins_per_episode,
                    'user_coins' => (int) ($user?->coins ?? 0),
                    'can_use_pack' => (bool) $pack,
                    'episodes_remaining' => (int) ($pack?->episodes_remaining ?? 0),
                    'requires_login' => $user === null,
                    'ad_unlock' => Ads::unlockOffer($user),
                ]]
            );
        }

        // No playable video yet ("coming soon"): answer with video_url null and record no view.
        $videoUrl = $this->bunny->playbackUrl($episode);

        if ($videoUrl !== null && ! request()->boolean('prefetch')) {
            $this->recordView($episode, $drama, $user);
        }

        $siblings = Episode::live()->where('drama_id', $drama->id)
            ->whereIn('number', [$episode->number - 1, $episode->number + 1])
            ->pluck('id', 'number');

        return $this->ok([
            'video_url' => $videoUrl,
            'episode' => (new EpisodeResource($episode))->withVideo(),
            'drama' => ['id' => $drama->id, 'slug' => $drama->slug, 'title' => $drama->title, 'total_episodes' => (int) $drama->total_episodes, 'poster_url' => $this->bunny->signAssetUrl($drama->poster_url)],
            'next_episode_id' => $siblings[$episode->number + 1] ?? null,
            'prev_episode_id' => $siblings[$episode->number - 1] ?? null,
        ]);
    }

    /** POST /episodes/{id}/view (auth optional): records the view of an episode that was prefetched. */
    public function view(int $id): JsonResponse
    {
        $episode = $this->findEpisode($id, 'drama');
        $user = Viewer::user();
        if (! $this->access->canWatch($user, $episode)) {
            throw new ApiException(__('api.episode_locked'), 'episode_locked', 402);
        }
        $recorded = $this->bunny->playbackUrl($episode) !== null;
        if ($recorded) {
            $this->recordView($episode, $episode->drama, $user);
        }

        return $this->ok(['recorded' => $recorded]);
    }

    protected function recordView(Episode $episode, Drama $drama, ?User $user): void
    {
        DB::transaction(function () use ($episode, $drama, $user) {
            EpisodeView::create([
                'episode_id' => $episode->id,
                'drama_id' => $drama->id,
                'company_id' => $drama->company_id,
                'user_id' => $user?->id,
                'viewed_on' => now()->toDateString(),
            ]);
            Episode::whereKey($episode->id)->increment('views');
            $drama->newQuery()->whereKey($drama->id)->increment('views');

            if ($user) {
                // Keep saved progress when the same episode is reopened; reset it only on a new episode.
                $history = WatchHistory::firstOrNew(['user_id' => $user->id, 'drama_id' => $drama->id]);
                if ($history->episode_id !== $episode->id) {
                    $history->episode_id = $episode->id;
                    $history->progress_seconds = 0;
                }
                $history->updated_at = now();
                $history->save();
            }
        });
    }

    /** POST /episodes/{id}/unlock {method: coins|episode_pack} */
    public function unlock(UnlockEpisodeRequest $request, int $id): JsonResponse
    {
        $episode = $this->findEpisode($id);
        $drama = $episode->drama;
        /** @var User $user */
        $user = $request->user();
        $method = $request->input('method');

        if ($this->access->canWatch($user, $episode)) {
            return $this->ok($this->unlockPayload($episode, $user, $method, true));
        }
        if ($method === 'ad') {
            return $this->unlockWithAd($episode, $user);
        }

        $already = DB::transaction(function () use ($episode, $drama, $user, $method) {
            $user = User::whereKey($user->id)->lockForUpdate()->first();

            // A concurrent request may have unlocked it while we waited for the lock.
            if (EpisodeUnlock::where('user_id', $user->id)->where('episode_id', $episode->id)->exists()) {
                return true;
            }

            if ($method === 'coins') {
                $cost = (int) $drama->coins_per_episode;
                if ($user->coins < $cost) {
                    throw new ApiException(__('api.insufficient_coins'), 'insufficient_coins', 402, ['unlock' => [
                        'episode_id' => $episode->id,
                        'coins_required' => $cost,
                        'user_coins' => (int) $user->coins,
                        'can_use_pack' => (bool) $user->activeEpisodePack(),
                    ]]);
                }
                $user->decrement('coins', $cost);
                EpisodeUnlock::create([
                    'user_id' => $user->id, 'episode_id' => $episode->id, 'method' => 'coins', 'coins_spent' => $cost,
                ]);
                $this->earnings->recordCoinUnlock($episode, $cost, $user->id);
            } else {
                $pack = $user->activeEpisodePack();
                if (! $pack) {
                    throw new ApiException(__('api.no_episode_pack'), 'no_episode_pack', 402, ['unlock' => [
                        'episode_id' => $episode->id,
                        'coins_required' => (int) $drama->coins_per_episode,
                        'user_coins' => (int) $user->coins,
                        'can_use_pack' => false,
                    ]]);
                }
                $pack->episodes_remaining = $pack->episodes_remaining - 1;
                if ($pack->episodes_remaining <= 0) {
                    $pack->status = 'expired';
                }
                $pack->save();
                EpisodeUnlock::create([
                    'user_id' => $user->id, 'episode_id' => $episode->id, 'method' => 'episode_pack',
                    'coins_spent' => 0, 'subscription_id' => $pack->id,
                ]);
                $this->earnings->recordPackUnlock($episode, $pack, $user->id);
            }

            return false;
        });

        $this->access->flush($user, $drama->id);
        $user->refresh();

        return $this->ok($this->unlockPayload($episode, $user, $method, $already));
    }

    /**
     * Rewarded ad: normally AdMob's server-side verification callback has already unlocked the episode
     * (see AdController::admobSsv). Until it arrives this answers 409 ad_reward_pending and the app retries.
     * With admob_ssv_required = 0 the app's word is trusted (still within the daily limit).
     */
    protected function unlockWithAd(Episode $episode, User $user): JsonResponse
    {
        if (! Ads::rewardedUnlockEnabled()) {
            throw new ApiException(__('api.ads_disabled'), 'ads_disabled', 403);
        }
        $limit = fn () => new ApiException(__('api.ad_limit_reached'), 'ad_limit_reached', 429, ['ad_unlock' => Ads::unlockOffer($user)]);

        if (Ads::flag('admob_ssv_required')) {
            $rejected = AdReward::where('user_id', $user->id)->where('episode_id', $episode->id)
                ->where('created_at', '>=', now()->subMinutes(10))->where('outcome', 'limit_reached')->exists();
            if ($rejected || Ads::unlocksToday($user) >= Ads::int('ad_unlocks_per_day')) {
                throw $limit();
            }
            throw new ApiException(__('api.ad_reward_pending'), 'ad_reward_pending', 409);
        }

        $outcome = app(AdUnlockService::class)->grant($user, $episode);
        if ($outcome === 'limit_reached') {
            throw $limit();
        }
        if ($outcome === 'disabled') {
            throw new ApiException(__('api.ads_disabled'), 'ads_disabled', 403);
        }

        return $this->ok($this->unlockPayload($episode, $user->refresh(), 'ad', $outcome === 'already_unlocked'));
    }

    protected function unlockPayload(Episode $episode, User $user, string $method, bool $already): array
    {
        $pack = $user->activeEpisodePack();

        return [
            'unlocked' => true,
            'already_unlocked' => $already,
            'method' => $method,
            'episode' => (new EpisodeResource($episode))->withVideo(),
            'user_coins' => (int) $user->coins,
            'episodes_remaining' => (int) ($pack?->episodes_remaining ?? 0),
            'ad_unlock' => Ads::unlockOffer($user),
        ];
    }

    /** POST /episodes/{id}/progress {progress_seconds} */
    public function progress(ProgressRequest $request, int $id): JsonResponse
    {
        $episode = $this->findEpisode($id, 'drama');
        $history = WatchHistory::updateOrCreate(
            ['user_id' => $request->user()->id, 'drama_id' => $episode->drama_id],
            ['episode_id' => $episode->id, 'progress_seconds' => (int) $request->input('progress_seconds')],
        );

        return $this->ok([
            'drama_id' => $history->drama_id,
            'episode_id' => $history->episode_id,
            'progress_seconds' => (int) $history->progress_seconds,
        ]);
    }
}
