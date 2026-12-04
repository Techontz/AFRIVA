<?php

namespace App\Http\Controllers\Api\V1\Studio;

use App\Http\Controllers\Api\V1\Concerns\ManagesDramas;
use App\Http\Controllers\Controller;
use App\Models\Drama;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\Request;

/** Company studio: strictly scoped to the authenticated user's company (other companies' dramas → 404). */
class DramaController extends Controller
{
    use ManagesDramas;

    protected function dramaScope(Request $request): Builder
    {
        return Drama::query()->where('company_id', $request->user()->company_id);
    }

    protected function forcedCompanyId(Request $request): ?int
    {
        return (int) $request->user()->company_id;
    }

    /**
     * Studios never publish directly: "published" (or "pending") means "submit for review".
     * A drama that is already live stays live while the studio edits it; "draft" takes it down.
     */
    protected function episodesNeedReview(): bool
    {
        return true;
    }

    protected function applyReviewRules(array $data, ?Drama $existing): array
    {
        $status = $data['status'] ?? null;
        if ($status === null) {
            if (! $existing) {
                $data['status'] = 'draft';
            }

            return $data;
        }
        if ($status === 'draft') {
            return $data;
        }
        if ($existing?->status === 'published') {
            $data['status'] = 'published';

            return $data;
        }
        if ($existing?->status === 'pending') {
            unset($data['status']); // still waiting: keep the original submission time

            return $data;
        }

        return array_merge($data, ['status' => 'pending', 'submitted_at' => now(), 'review_note' => null]);
    }
}
