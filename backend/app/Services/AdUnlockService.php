<?php

namespace App\Services;

use App\Models\Episode;
use App\Models\EpisodeUnlock;
use App\Models\User;
use App\Support\Ads;
use Illuminate\Support\Facades\DB;

/** Unlocks one episode for a watched rewarded ad, within the daily limit. */
class AdUnlockService
{
    public function __construct(protected EpisodeAccessService $access) {}

    /** @return string unlocked | already_unlocked | limit_reached | disabled */
    public function grant(User $user, Episode $episode): string
    {
        if (! Ads::rewardedUnlockEnabled()) {
            return 'disabled';
        }
        if ($this->access->canWatch($user, $episode)) {
            return 'already_unlocked';
        }

        $outcome = DB::transaction(function () use ($user, $episode) {
            // Serialise this user's unlocks so two ads finishing together cannot pass the daily limit.
            User::whereKey($user->id)->lockForUpdate()->first();
            if (EpisodeUnlock::where('user_id', $user->id)->where('episode_id', $episode->id)->exists()) {
                return 'already_unlocked';
            }
            if (Ads::unlocksToday($user) >= Ads::int('ad_unlocks_per_day')) {
                return 'limit_reached';
            }
            EpisodeUnlock::create([
                'user_id' => $user->id, 'episode_id' => $episode->id, 'method' => 'ad', 'coins_spent' => 0,
            ]);

            return 'unlocked';
        });

        $this->access->flush($user, (int) $episode->drama_id);

        return $outcome;
    }
}
