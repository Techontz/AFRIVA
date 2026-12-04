<?php

namespace App\Http\Controllers\Api\V1\Admin;

use App\Http\Controllers\Api\V1\Concerns\ManagesDramas;
use App\Exceptions\ApiException;
use App\Http\Controllers\Controller;
use App\Http\Resources\ManagedDramaResource;
use App\Http\Resources\StudioEpisodeResource;
use App\Models\Episode;
use App\Models\Drama;
use App\Support\CatalogCache;
use Illuminate\Database\Eloquent\Builder;
use Illuminate\Http\JsonResponse;
use Illuminate\Http\Request;

/** Super admin: all dramas of all companies. */
class DramaController extends Controller
{
    use ManagesDramas;

    protected function dramaScope(Request $request): Builder
    {
        return Drama::query();
    }

    protected function forcedCompanyId(Request $request): ?int
    {
        return null;
    }

    /** POST admin/dramas/{drama}/approve: a pending (or rejected) submission goes live. */
    public function approve(Request $request, int $drama): JsonResponse
    {
        return $this->review($request, $drama, 'published', null, __('api.drama_approved'));
    }

    /** POST admin/dramas/{drama}/reject {reason}: sends a submission back to the studio with a note. */
    public function reject(Request $request, int $drama): JsonResponse
    {
        $data = $request->validate(['reason' => ['required', 'string', 'max:1000']]);

        return $this->review($request, $drama, 'rejected', trim($data['reason']), __('api.drama_rejected'));
    }

    protected function review(Request $request, int $id, string $status, ?string $note, string $message): JsonResponse
    {
        $model = $this->findDrama($request, $id);
        if (! in_array($model->status, ['pending', 'rejected'], true) || $model->status === $status) {
            throw new ApiException(__('api.drama_not_pending'), 'not_pending', 409);
        }
        $model->forceFill([
            'status' => $status,
            'review_note' => $note,
            'reviewed_at' => now(),
            'reviewed_by' => $request->user()->id,
        ])->save();
        // Approving a series approves the episodes submitted with it.
        if ($status === 'published') {
            $model->episodes()->where('review_status', 'pending')->update([
                'review_status' => 'approved', 'review_note' => null, 'reviewed_at' => now(), 'reviewed_by' => $request->user()->id,
            ]);
            $model->refreshEpisodeCount();
        }
        CatalogCache::flush();

        return $this->ok(new ManagedDramaResource($model->load(['categories', 'tags', 'company'])), ['message' => $message]);
    }

    // ---- Episode review queue ----------------------------------------------

    /**
     * GET admin/episodes/review?status=pending|rejected: studio episodes waiting for review, oldest first,
     * with their drama and company so the admin can watch and decide.
     */
    public function episodeQueue(Request $request): JsonResponse
    {
        $status = in_array($request->query('status'), ['pending', 'rejected'], true) ? $request->query('status') : 'pending';
        $page = Episode::query()->with('drama.company')->where('review_status', $status)
            ->orderBy('submitted_at')->orderBy('id')
            ->paginate($this->perPage(20));

        $rows = collect($page->items())->map(fn (Episode $e) => array_merge(
            (new StudioEpisodeResource($e))->resolve($request),
            ['drama' => [
                'id' => $e->drama->id, 'title' => $e->drama->title, 'slug' => $e->drama->slug, 'status' => $e->drama->status,
                'poster_url' => app(\App\Services\BunnyStream::class)->signAssetUrl($e->drama->poster_url),
                'company' => $e->drama->company?->name,
            ]],
        ));

        return $this->ok($rows, [
            'current_page' => $page->currentPage(), 'last_page' => $page->lastPage(),
            'per_page' => $page->perPage(), 'total' => $page->total(),
        ]);
    }

    /** POST admin/dramas/{drama}/episodes/{episode}/approve */
    public function approveEpisode(Request $request, int $drama, int $episode): JsonResponse
    {
        return $this->reviewEpisode($request, $drama, $episode, 'approved', null, __('api.episode_approved'));
    }

    /** POST admin/dramas/{drama}/episodes/{episode}/reject {reason} */
    public function rejectEpisode(Request $request, int $drama, int $episode): JsonResponse
    {
        $data = $request->validate(['reason' => ['required', 'string', 'max:1000']]);

        return $this->reviewEpisode($request, $drama, $episode, 'rejected', trim($data['reason']), __('api.episode_rejected'));
    }

    protected function reviewEpisode(Request $request, int $dramaId, int $episodeId, string $status, ?string $note, string $message): JsonResponse
    {
        $model = $this->findDrama($request, $dramaId);
        $ep = $model->episodes()->whereKey($episodeId)->firstOrFail();
        if ($ep->review_status === $status || $ep->review_status === 'approved') {
            throw new ApiException(__('api.episode_not_pending'), 'not_pending', 409);
        }
        $ep->forceFill([
            'review_status' => $status, 'review_note' => $note,
            'reviewed_at' => now(), 'reviewed_by' => $request->user()->id,
        ])->save();
        $model->refreshEpisodeCount();
        CatalogCache::flush();

        return $this->ok(new StudioEpisodeResource($ep->setRelation('drama', $model)), ['message' => $message]);
    }
}
