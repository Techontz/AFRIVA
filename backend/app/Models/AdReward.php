<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Model;

/** One AdMob server-side verification callback (deduplicated by Google's transaction id). */
class AdReward extends Model
{
    protected $fillable = ['transaction_id', 'user_id', 'episode_id', 'ad_unit', 'reward_item', 'reward_amount', 'outcome'];

    protected function casts(): array
    {
        return ['reward_amount' => 'integer'];
    }
}
