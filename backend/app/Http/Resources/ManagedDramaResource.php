<?php

namespace App\Http\Resources;

use Illuminate\Http\Request;

/** Drama JSON for Admin and Studio: adds the long description and the review state. @mixin \App\Models\Drama */
class ManagedDramaResource extends DramaResource
{
    public function toArray(Request $request): array
    {
        // Managers see every episode, including ones waiting for review; viewers only see live ones.
        $all = $this->episodes_all_count ?? $this->episodes()->count();
        $pending = $this->episodes_pending_count ?? $this->episodes()->where('review_status', 'pending')->count();

        return array_merge(parent::toArray($request), [
            'total_episodes' => (int) $all,
            'live_episodes' => (int) $this->total_episodes,
            'pending_episodes' => (int) $pending,
            'description' => $this->description,
            'review_note' => $this->review_note,
            'submitted_at' => $this->submitted_at?->toIso8601String(),
            'reviewed_at' => $this->reviewed_at?->toIso8601String(),
        ]);
    }
}
