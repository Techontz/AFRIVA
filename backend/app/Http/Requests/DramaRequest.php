<?php

namespace App\Http\Requests;

use App\Models\Drama;
use Illuminate\Foundation\Http\FormRequest;
use Illuminate\Validation\Rule;

class DramaRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        return [
            // Studio requests are always scoped to the user's own company, so company_id is dropped there.
            'company_id' => $this->is('api/v1/admin/*')
                ? [$this->isAdminCreate() ? 'required' : 'sometimes', 'integer', 'exists:companies,id']
                : ['exclude'],
            'title' => [$this->isMethod('post') ? 'required' : 'sometimes', 'string', 'max:190'],
            'slug' => ['nullable', 'string', 'max:190', 'alpha_dash'],
            'synopsis' => ['nullable', 'string', 'max:10000'],
            // Long write-up in a small Markdown subset (## headings, **bold**, *italic*, - lists, blank-line paragraphs).
            'description' => ['nullable', 'string', 'max:50000'],
            'poster_url' => ['nullable', 'string', 'max:500'],
            'backdrop_url' => ['nullable', 'string', 'max:500'],
            'poster' => ['nullable', 'image', 'max:8192'],
            'backdrop' => ['nullable', 'image', 'max:8192'],
            'free_episodes' => ['sometimes', 'integer', 'min:0', 'max:1000'],
            'coins_per_episode' => ['sometimes', 'integer', 'min:0', 'max:100000'],
            // Admin sets any status; for Studio "published"/"pending" mean "submit for review".
            'status' => ['sometimes', Rule::in($this->is('api/v1/admin/*') ? Drama::STATUSES : ['draft', 'pending', 'published'])],
            'review_note' => $this->is('api/v1/admin/*') ? ['nullable', 'string', 'max:1000'] : ['exclude'],
            'is_featured' => ['sometimes', 'boolean'],
            'badge' => ['nullable', Rule::in(['hot', 'new', 'vip'])],
            'language' => ['nullable', 'string', 'max:20'],
            'release_date' => ['nullable', 'date'],
            'category_ids' => ['sometimes', 'array'],
            'category_ids.*' => ['integer', 'exists:categories,id'],
            'tags' => ['sometimes', 'array'],
            'tags.*' => ['string', 'max:60'],
        ];
    }

    protected function isAdminCreate(): bool
    {
        return $this->isMethod('post') && $this->is('api/v1/admin/*');
    }

    protected function prepareForValidation(): void
    {
        // Allow multipart clients to send tags/category_ids as comma-separated strings.
        // An empty multipart field arrives as null (ConvertEmptyStringsToNull) and means "clear the list".
        foreach (['tags', 'category_ids'] as $key) {
            if ($this->has($key) && $this->input($key) === null) {
                $this->merge([$key => []]);
            } elseif (is_string($this->input($key))) {
                $this->merge([$key => array_values(array_filter(array_map('trim', explode(',', $this->input($key))), 'strlen'))]);
            }
        }
    }
}
