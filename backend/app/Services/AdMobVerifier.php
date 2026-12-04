<?php

namespace App\Services;

use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;

/**
 * Verifies AdMob rewarded-ad server-side verification (SSV) callbacks.
 * Google signs everything before "&signature=" in the raw query string with ECDSA/SHA-256; the public keys
 * are published at KEYS_URL and rotate, so they are cached for a day and refetched when a key id is unknown.
 *
 * @see https://developers.google.com/admob/android/ssv
 */
class AdMobVerifier
{
    public const KEYS_URL = 'https://www.gstatic.com/admob/reward/verifier-keys.json';

    private const CACHE_KEY = 'admob:ssv_keys';

    /** @param string $rawQuery the untouched query string (parameter order matters for the signature) */
    public function verify(string $rawQuery): bool
    {
        $pos = strpos($rawQuery, '&signature=');
        if ($pos === false) {
            return false;
        }
        $message = substr($rawQuery, 0, $pos);
        parse_str(substr($rawQuery, $pos + 1), $tail);
        $signature = $this->base64UrlDecode((string) ($tail['signature'] ?? ''));
        $keyId = (string) ($tail['key_id'] ?? '');
        if ($signature === '' || $keyId === '') {
            return false;
        }

        $pem = $this->keys()[$keyId] ?? $this->keys(refresh: true)[$keyId] ?? null;
        if (! $pem) {
            return false;
        }

        return openssl_verify($message, $signature, $pem, OPENSSL_ALGO_SHA256) === 1;
    }

    /** @return array<string,string> key id => PEM public key */
    protected function keys(bool $refresh = false): array
    {
        if ($refresh) {
            // At most one forced refetch per minute, so forged key ids cannot hammer Google.
            if (! Cache::add(self::CACHE_KEY.':refresh', 1, 60)) {
                return [];
            }
            Cache::forget(self::CACHE_KEY);
        }

        return Cache::remember(self::CACHE_KEY, now()->addDay(), function () {
            try {
                $keys = Http::timeout(5)->get(self::KEYS_URL)->throw()->json('keys', []);
            } catch (\Throwable $e) {
                Log::warning('AdMob SSV keys could not be fetched: '.$e->getMessage());

                return [];
            }
            $map = [];
            foreach ((array) $keys as $key) {
                if (isset($key['keyId'], $key['pem'])) {
                    $map[(string) $key['keyId']] = (string) $key['pem'];
                }
            }

            return $map;
        }) ?: [];
    }

    protected function base64UrlDecode(string $value): string
    {
        $value = strtr($value, '-_', '+/');

        return (string) base64_decode($value.str_repeat('=', (4 - strlen($value) % 4) % 4), true);
    }
}
