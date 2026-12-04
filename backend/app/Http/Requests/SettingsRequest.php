<?php

namespace App\Http\Requests;

use App\Models\Setting;
use Illuminate\Foundation\Http\FormRequest;

class SettingsRequest extends FormRequest
{
    public function authorize(): bool
    {
        return true;
    }

    public function rules(): array
    {
        $links = [];
        foreach (Setting::SOCIAL_KEYS as $key) {
            $links[$key] = $links["settings.$key"] = ['sometimes', 'nullable', 'url:http,https', 'max:255'];
        }

        $text = fn (int $max) => ['sometimes', 'nullable', 'string', 'max:'.$max];
        $adRules = [
            'admob_publisher_id' => ['sometimes', 'nullable', 'string', 'regex:/^(ca-app-)?pub-\d{10,20}$/'],
            'adsense_publisher_id' => ['sometimes', 'nullable', 'string', 'regex:/^(ca-)?pub-\d{10,20}$/'],
            'admob_android_rewarded_unit' => ['sometimes', 'nullable', 'string', 'regex:/^ca-app-pub-\d{10,20}\/\d{5,20}$/'],
            'admob_android_interstitial_unit' => ['sometimes', 'nullable', 'string', 'regex:/^ca-app-pub-\d{10,20}\/\d{5,20}$/'],
            'admob_ios_rewarded_unit' => ['sometimes', 'nullable', 'string', 'regex:/^ca-app-pub-\d{10,20}\/\d{5,20}$/'],
            'admob_ios_interstitial_unit' => ['sometimes', 'nullable', 'string', 'regex:/^ca-app-pub-\d{10,20}\/\d{5,20}$/'],
            'adsense_slot_banner' => ['sometimes', 'nullable', 'string', 'regex:/^\d{5,20}$/'],
            'adsense_slot_article' => ['sometimes', 'nullable', 'string', 'regex:/^\d{5,20}$/'],
            'ad_unlocks_per_day' => ['sometimes', 'nullable', 'integer', 'min:0', 'max:100'],
            'interstitial_every_episodes' => ['sometimes', 'nullable', 'integer', 'min:0', 'max:100'],
            'interstitial_min_minutes' => ['sometimes', 'nullable', 'integer', 'min:0', 'max:1440'],
            'ads_txt_extra' => $text(5000),
            'app_ad_network' => ['sometimes', 'nullable', 'in:applovin,admob'],
            'applovin_sdk_key' => ['sometimes', 'nullable', 'string', 'regex:/^[A-Za-z0-9_\-]{20,120}$/'],
            'applovin_android_rewarded_unit' => ['sometimes', 'nullable', 'string', 'regex:/^[a-f0-9]{16}$/i'],
            'applovin_android_interstitial_unit' => ['sometimes', 'nullable', 'string', 'regex:/^[a-f0-9]{16}$/i'],
            'applovin_ios_rewarded_unit' => ['sometimes', 'nullable', 'string', 'regex:/^[a-f0-9]{16}$/i'],
            'applovin_ios_interstitial_unit' => ['sometimes', 'nullable', 'string', 'regex:/^[a-f0-9]{16}$/i'],
            'applovin_event_key' => $text(200),
            'vast_tag_url' => ['sometimes', 'nullable', 'url:https', 'max:2000'],
            'vast_skip_after' => ['sometimes', 'nullable', 'integer', 'min:0', 'max:60'],
            'web_ad_network' => ['sometimes', 'nullable', 'in:adsense,adsterra'],
            'adsterra_banner_code' => $text(5000),
            'adsterra_native_code' => $text(5000),
            'contact_phone' => $text(40),
            'contact_whatsapp' => $text(40),
            'contact_address' => $text(300),
        ];
        foreach (Setting::FLAG_KEYS as $key) {
            $adRules[$key] = ['sometimes', 'nullable', 'boolean'];
        }
        // The admin page sends either flat keys or a nested "settings" map: validate both shapes.
        foreach ($adRules as $key => $rule) {
            $links[$key] = $links["settings.$key"] = $rule;
        }

        return $links + [
            'settings' => ['sometimes', 'array'],
            'platform_name' => ['sometimes', 'string', 'max:100'],
            'support_email' => ['sometimes', 'email'],
            'default_currency' => ['sometimes', 'string', 'size:3'],
            'coin_value_tzs' => ['sometimes', 'numeric', 'min:0'],
            'creator_revenue_share_percent' => ['sometimes', 'numeric', 'min:0', 'max:100'],
            'settings.creator_revenue_share_percent' => ['sometimes', 'numeric', 'min:0', 'max:100'],
            'infra_monthly_budget_usd' => ['sometimes', 'nullable', 'numeric', 'min:0', 'max:1000000'],
            'settings.infra_monthly_budget_usd' => ['sometimes', 'nullable', 'numeric', 'min:0', 'max:1000000'],
        ];
    }
}
