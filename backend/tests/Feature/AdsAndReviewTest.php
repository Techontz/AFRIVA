<?php

namespace Tests\Feature;

use App\Models\AdReward;
use App\Models\EpisodeUnlock;
use App\Models\Setting;
use App\Models\User;
use App\Services\AdMobVerifier;
use Illuminate\Support\Facades\Http;

class AdsAndReviewTest extends ApiTestCase
{
    /** @var \OpenSSLAsymmetricKey */
    protected $signingKey;

    protected function setUp(): void
    {
        parent::setUp();
        $this->signingKey = openssl_pkey_new(['private_key_type' => OPENSSL_KEYTYPE_EC, 'curve_name' => 'prime256v1']);
        $pem = openssl_pkey_get_details($this->signingKey)['key'];
        Http::fake([AdMobVerifier::KEYS_URL => Http::response(['keys' => [['keyId' => 1234, 'pem' => $pem]]])]);
    }

    /** Builds a callback query string signed the way AdMob does (signature + key_id last). */
    protected function ssvQuery(array $params): string
    {
        $message = http_build_query($params);
        openssl_sign($message, $signature, $this->signingKey, OPENSSL_ALGO_SHA256);
        $sig = rtrim(strtr(base64_encode($signature), '+/', '-_'), '=');

        return $message.'&signature='.$sig.'&key_id=1234';
    }

    /** The auth guard caches the first user of a test; forget it so each call uses its own token. */
    protected function as(string $token): static
    {
        $this->app['auth']->forgetGuards();

        return $this->withToken($token);
    }

    protected function admin(): User
    {
        return User::create(['name' => 'Admin', 'email' => 'admin@afriva.com', 'password' => 'password', 'role' => 'super_admin']);
    }

    protected function ssv(User $user, int $episodeId, string $tx = 'tx-1')
    {
        return $this->get('/api/v1/ads/admob/ssv?'.$this->ssvQuery([
            'ad_network' => '5450213213286189855', 'ad_unit' => '1234567890', 'custom_data' => 'episode:'.$episodeId,
            'reward_amount' => 1, 'reward_item' => 'episode', 'timestamp' => now()->getTimestampMs(),
            'transaction_id' => $tx, 'user_id' => (string) $user->id,
        ]));
    }

    public function test_public_ads_config_and_ads_txt_lines(): void
    {
        Setting::put('admob_publisher_id', 'ca-app-pub-1234567890123456');
        Setting::put('adsense_publisher_id', 'pub-6543210987654321');
        Setting::put('admob_android_rewarded_unit', 'ca-app-pub-1234567890123456/1111111111');
        Setting::put('ads_txt_extra', "  \nexample.com, 42, RESELLER\n");

        $data = $this->getJson('/api/v1/ads/config')->assertOk()->json('data');

        $this->assertTrue($data['enabled']);
        $this->assertSame('ca-app-pub-1234567890123456/1111111111', $data['admob']['android']['rewarded']);
        $this->assertSame('', $data['admob']['ios']['rewarded']);
        $this->assertSame('ca-pub-6543210987654321', $data['adsense']['client']);
        $this->assertSame("google.com, pub-1234567890123456, DIRECT, f08c47fec0942fa0\nexample.com, 42, RESELLER\n", $data['app_ads_txt']);
        $this->assertStringStartsWith('google.com, pub-6543210987654321, DIRECT', $data['ads_txt']);
        $this->assertSame(['enabled' => true, 'per_day' => 5], $data['rewarded_unlock']);
    }

    public function test_locked_episode_offers_an_ad_unlock_to_logged_in_viewers_only(): void
    {
        $locked = $this->episode(5);
        $this->getJson("/api/v1/episodes/{$locked->id}/play")->assertStatus(402)
            ->assertJsonPath('unlock.ad_unlock.available', false);

        $token = $this->tokenFor($this->viewer());
        $this->as($token)->getJson("/api/v1/episodes/{$locked->id}/play")->assertStatus(402)
            ->assertJsonPath('unlock.ad_unlock', ['available' => true, 'remaining_today' => 5, 'per_day' => 5]);
    }

    public function test_verified_ssv_callback_unlocks_the_episode_once(): void
    {
        $user = $this->viewer();
        $episode = $this->episode(5);
        $token = $this->tokenFor($user);

        // Before Google's callback the app is told to wait.
        $this->as($token)->postJson("/api/v1/episodes/{$episode->id}/unlock", ['method' => 'ad'])
            ->assertStatus(409)->assertJsonPath('code', 'ad_reward_pending');

        $this->ssv($user, $episode->id)->assertOk();
        $this->ssv($user, $episode->id)->assertOk(); // AdMob retry: same transaction, no second row

        $this->assertSame(1, AdReward::count());
        $this->assertSame('unlocked', AdReward::first()->outcome);
        $this->assertDatabaseHas('episode_unlocks', ['user_id' => $user->id, 'episode_id' => $episode->id, 'method' => 'ad']);

        $this->as($token)->postJson("/api/v1/episodes/{$episode->id}/unlock", ['method' => 'ad'])
            ->assertOk()->assertJsonPath('data.unlocked', true)->assertJsonPath('data.ad_unlock.remaining_today', 4);
        $this->as($token)->getJson("/api/v1/episodes/{$episode->id}/play")->assertOk();
    }

    public function test_forged_or_tampered_callbacks_are_rejected(): void
    {
        $user = $this->viewer();
        $query = $this->ssvQuery(['custom_data' => 'episode:'.$this->episode(5)->id, 'transaction_id' => 'tx-9', 'user_id' => (string) $user->id]);

        $this->get('/api/v1/ads/admob/ssv?'.str_replace('tx-9', 'tx-8', $query))->assertStatus(400);
        $this->get('/api/v1/ads/admob/ssv?transaction_id=x&user_id=1&signature=abc&key_id=1234')->assertStatus(400);
        $this->assertSame(0, EpisodeUnlock::count());
    }

    public function test_daily_limit_applies(): void
    {
        Setting::put('ad_unlocks_per_day', '2');
        $user = $this->viewer();
        $token = $this->tokenFor($user);

        $this->ssv($user, $this->episode(4)->id, 'a')->assertOk();
        $this->ssv($user, $this->episode(5)->id, 'b')->assertOk();
        $this->ssv($user, $this->episode(6)->id, 'c')->assertOk();

        $this->assertSame('limit_reached', AdReward::where('transaction_id', 'c')->value('outcome'));
        $this->assertSame(2, EpisodeUnlock::where('method', 'ad')->count());
        $this->as($token)->postJson('/api/v1/episodes/'.$this->episode(6)->id.'/unlock', ['method' => 'ad'])
            ->assertStatus(429)->assertJsonPath('code', 'ad_limit_reached');
    }

    public function test_client_trusted_mode_and_disabled_ads(): void
    {
        Setting::put('admob_ssv_required', '0');
        $token = $this->tokenFor($this->viewer());
        $this->as($token)->postJson('/api/v1/episodes/'.$this->episode(4)->id.'/unlock', ['method' => 'ad'])
            ->assertOk()->assertJsonPath('data.method', 'ad');

        Setting::put('ads_enabled', '0');
        $this->as($token)->postJson('/api/v1/episodes/'.$this->episode(5)->id.'/unlock', ['method' => 'ad'])
            ->assertStatus(403)->assertJsonPath('code', 'ads_disabled');
        $this->assertSame('', $this->getJson('/api/v1/ads/config')->json('data.adsense.client'));
    }

    public function test_admin_saves_ad_settings_with_validation(): void
    {
        $token = $this->tokenFor($this->admin());
        $this->as($token)->putJson('/api/v1/admin/settings', ['admob_android_rewarded_unit' => 'not-an-id'])
            ->assertStatus(422);
        $this->as($token)->putJson('/api/v1/admin/settings', [
            'admob_android_rewarded_unit' => ' ca-app-pub-1234567890123456/1111111111 ',
            'ads_enabled' => false,
            'contact_phone' => '+255 700 000 000',
        ])->assertOk()->assertJsonPath('data.ads_enabled', '0')
            ->assertJsonPath('data.admob_android_rewarded_unit', 'ca-app-pub-1234567890123456/1111111111');
        $this->getJson('/api/v1/site-info')->assertJsonPath('data.contact.phone', '+255 700 000 000');
    }

    // ---- Review workflow ----------------------------------------------------

    public function test_studio_submissions_wait_for_admin_review(): void
    {
        $studio = $this->tokenFor(User::where('email', 'kilima-studios@afriva.com')->firstOrFail());
        $admin = $this->tokenFor($this->admin());

        $created = $this->as($studio)->postJson('/api/v1/studio/dramas', [
            'title' => 'Mama Ntilie', 'status' => 'published', 'description' => "## Story\n\nA **long** write-up.",
        ])->assertCreated()->assertJsonPath('data.status', 'pending')
            ->assertJsonPath('data.description', "## Story\n\nA **long** write-up.");
        $id = $created->json('data.id');
        $this->assertNotNull($created->json('data.submitted_at'));
        $this->getJson('/api/v1/dramas/mama-ntilie')->assertNotFound();

        $this->as($admin)->getJson('/api/v1/admin/dramas?status=pending')->assertJsonPath('meta.total', 1);
        $this->as($admin)->getJson('/api/v1/admin/dashboard')->assertJsonPath('data.pending_reviews', 1);

        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/reject", [])->assertStatus(422);
        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/reject", ['reason' => 'Poster is blurry'])
            ->assertOk()->assertJsonPath('data.status', 'rejected')->assertJsonPath('data.review_note', 'Poster is blurry');

        // Studio fixes it and resubmits; then the admin approves.
        $this->as($studio)->putJson("/api/v1/studio/dramas/$id", ['status' => 'published'])
            ->assertOk()->assertJsonPath('data.status', 'pending')->assertJsonPath('data.review_note', null);
        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/approve")->assertOk()->assertJsonPath('data.status', 'published');
        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/approve")->assertStatus(409);

        $this->getJson('/api/v1/dramas/mama-ntilie')->assertOk()
            ->assertJsonPath('data.description', "## Story\n\nA **long** write-up.");

        // Editing a live drama keeps it live; the studio can still take it down.
        $this->as($studio)->putJson("/api/v1/studio/dramas/$id", ['title' => 'Mama Ntilie 2', 'status' => 'published'])
            ->assertJsonPath('data.status', 'published');
        $this->as($studio)->putJson("/api/v1/studio/dramas/$id", ['status' => 'draft'])->assertJsonPath('data.status', 'draft');
        $this->as($studio)->putJson("/api/v1/studio/dramas/$id", ['status' => 'rejected'])->assertStatus(422);
    }

    public function test_studio_cannot_approve_and_episode_descriptions_are_saved(): void
    {
        $studio = $this->tokenFor(User::where('email', 'kilima-studios@afriva.com')->firstOrFail());
        $this->as($studio)->postJson("/api/v1/admin/dramas/{$this->drama->id}/approve")->assertForbidden();

        $ep = $this->episode(1);
        $this->as($studio)->putJson("/api/v1/studio/dramas/{$this->drama->id}/episodes/{$ep->id}", ['description' => 'Ep one recap.'])
            ->assertOk()->assertJsonPath('data.description', 'Ep one recap.');
        $this->assertSame('Ep one recap.', collect($this->getJson("/api/v1/dramas/{$this->drama->slug}")->json('data.episodes'))->firstWhere('number', 1)['description']);
    }

    public function test_admin_dashboard_ranks_series_by_revenue(): void
    {
        $other = $this->makeDrama($this->drama->company, 'Second Show', 6);
        $user = $this->viewer();
        $earn = app(\App\Services\EarningsService::class);
        $earn->recordCoinUnlock($this->episode(6), 30, $user->id);
        $earn->recordCoinUnlock($other->episodes()->where('number', 6)->first(), 300, $user->id);

        $rows = $this->as($this->tokenFor($this->admin()))->getJson('/api/v1/admin/dashboard')
            ->assertOk()->json('data.top_earning_dramas');

        $this->assertSame(['Second Show', $this->drama->title], array_column($rows, 'title'));
        $this->assertSame(1, $rows[0]['rank']);
        $this->assertGreaterThan($rows[1]['revenue'], $rows[0]['revenue']);
        $this->assertGreaterThan(0, $rows[0]['studio_share']);
        $this->assertSame($rows[0]['revenue'], $rows[0]['revenue_30d']);
    }

    public function test_studio_episodes_wait_for_admin_approval(): void
    {
        $studio = $this->tokenFor(User::where('email', 'kilima-studios@afriva.com')->firstOrFail());
        $admin = $this->tokenFor($this->admin());
        $drama = $this->drama; // published, owned by Kilima
        $liveCount = (int) $drama->fresh()->total_episodes;

        // A studio adds a new episode: hidden from viewers until approved.
        $ep = $this->as($studio)->postJson("/api/v1/studio/dramas/{$drama->id}/episodes", [
            'title' => 'Bonus', 'video_url' => 'https://example.com/bonus.mp4', 'is_free' => true,
        ])->assertCreated()->assertJsonPath('data.review_status', 'pending')->json('data');
        $this->assertSame($liveCount, (int) $drama->fresh()->total_episodes);
        $this->assertNotContains($ep['id'], array_column($this->getJson("/api/v1/dramas/{$drama->slug}")->json('data.episodes'), 'id'));
        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => ''])->getJson("/api/v1/episodes/{$ep['id']}/play")->assertNotFound();

        // Admin sees it in the queue and on the dashboard.
        $this->as($admin)->getJson('/api/v1/admin/episodes/review')->assertOk()
            ->assertJsonPath('meta.total', 1)->assertJsonPath('data.0.id', $ep['id'])
            ->assertJsonPath('data.0.drama.title', $drama->title);
        $this->as($admin)->getJson('/api/v1/admin/dashboard')->assertJsonPath('data.pending_episodes', 1);

        // Reject needs a reason, then the studio sees the note.
        $this->as($admin)->postJson("/api/v1/admin/dramas/{$drama->id}/episodes/{$ep['id']}/reject", [])->assertStatus(422);
        $this->as($admin)->postJson("/api/v1/admin/dramas/{$drama->id}/episodes/{$ep['id']}/reject", ['reason' => 'Audio is missing'])
            ->assertOk()->assertJsonPath('data.review_status', 'rejected')->assertJsonPath('data.review_note', 'Audio is missing');

        // Studio replaces the video: back in the queue; admin approves; viewers see it.
        $this->as($studio)->putJson("/api/v1/studio/dramas/{$drama->id}/episodes/{$ep['id']}", ['video_url' => 'https://example.com/bonus-v2.mp4'])
            ->assertOk()->assertJsonPath('data.review_status', 'pending');
        $this->as($admin)->postJson("/api/v1/admin/dramas/{$drama->id}/episodes/{$ep['id']}/approve")
            ->assertOk()->assertJsonPath('data.review_status', 'approved');
        $this->as($admin)->postJson("/api/v1/admin/dramas/{$drama->id}/episodes/{$ep['id']}/approve")->assertStatus(409);
        $this->assertSame($liveCount + 1, (int) $drama->fresh()->total_episodes);
        $this->app['auth']->forgetGuards();
        $this->withHeaders(['Authorization' => ''])->getJson("/api/v1/dramas/{$drama->slug}")->assertOk();
        $this->assertContains($ep['id'], array_column($this->getJson("/api/v1/dramas/{$drama->slug}")->json('data.episodes'), 'id'));

        // Text edits keep it live; admin-created episodes are live at once.
        $this->as($studio)->putJson("/api/v1/studio/dramas/{$drama->id}/episodes/{$ep['id']}", ['title' => 'Bonus!'])
            ->assertJsonPath('data.review_status', 'approved');
        $this->as($admin)->postJson("/api/v1/admin/dramas/{$drama->id}/episodes", ['title' => 'By admin', 'video_url' => 'https://example.com/a.mp4'])
            ->assertCreated()->assertJsonPath('data.review_status', 'approved');
    }

    public function test_approving_a_series_approves_its_submitted_episodes(): void
    {
        $studio = $this->tokenFor(User::where('email', 'kilima-studios@afriva.com')->firstOrFail());
        $admin = $this->tokenFor($this->admin());
        $id = $this->as($studio)->postJson('/api/v1/studio/dramas', ['title' => 'New Show', 'status' => 'published'])->json('data.id');
        foreach ([1, 2] as $n) {
            $this->as($studio)->postJson("/api/v1/studio/dramas/$id/episodes", ['number' => $n, 'video_url' => "https://example.com/$n.mp4"])
                ->assertJsonPath('data.review_status', 'pending');
        }
        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/approve")->assertOk();
        $this->assertSame(2, (int) \App\Models\Drama::find($id)->total_episodes);
        $this->as($admin)->getJson('/api/v1/admin/episodes/review')->assertJsonPath('meta.total', 0);
    }

    public function test_applovin_max_reward_callback_and_new_ad_config(): void
    {
        Setting::put('applovin_event_key', 'secret-key');
        Setting::put('applovin_sdk_key', str_repeat('a', 86));
        Setting::put('applovin_android_rewarded_unit', '0123456789abcdef');
        Setting::put('vast_enabled', '1');
        Setting::put('vast_tag_url', 'https://ads.example.com/vast.xml');
        Setting::put('web_ad_network', 'adsterra');
        Setting::put('adsterra_banner_code', '<script src="https://x.example/b.js"></script>');

        $cfg = $this->getJson('/api/v1/ads/config')->assertOk()->json('data');
        $this->assertSame('applovin', $cfg['app_network']);
        $this->assertSame('0123456789abcdef', $cfg['applovin']['android']['rewarded']);
        $this->assertSame(['enabled' => true, 'tag_url' => 'https://ads.example.com/vast.xml', 'skip_after' => 5], $cfg['vast']);
        $this->assertSame('adsterra', $cfg['web']['network']);
        $this->assertStringNotContainsString('secret-key', json_encode($cfg));

        $user = $this->viewer();
        $ep = $this->episode(5);
        $q = fn ($id, $token) => '/api/v1/ads/applovin/reward?'.http_build_query([
            'user_id' => $user->id, 'custom_data' => 'episode:'.$ep->id, 'event_id' => $id, 'event_token' => $token, 'ad_unit' => '0123456789abcdef',
        ]);
        $this->get($q('ev-1', hash('sha256', 'ev-1wrong')))->assertStatus(400);
        $this->get($q('ev-1', hash('sha256', 'ev-1secret-key')))->assertOk();
        $this->get($q('ev-1', hash('sha256', 'ev-1secret-key')))->assertOk(); // retry: no double grant
        $this->assertSame(1, AdReward::count());
        $this->assertDatabaseHas('episode_unlocks', ['user_id' => $user->id, 'episode_id' => $ep->id, 'method' => 'ad']);

        $admin = $this->tokenFor($this->admin());
        $this->as($admin)->putJson('/api/v1/admin/settings', ['applovin_android_rewarded_unit' => 'nope'])->assertStatus(422);
        $this->as($admin)->putJson('/api/v1/admin/settings', ['vast_tag_url' => 'http://insecure.example/v.xml'])->assertStatus(422);
        $this->as($admin)->putJson('/api/v1/admin/settings', ['app_ad_network' => 'admob', 'vast_enabled' => false])->assertOk()
            ->assertJsonPath('data.vast_enabled', '0');
    }

    public function test_admin_creates_series_with_cover_and_adds_episodes(): void
    {
        \Illuminate\Support\Facades\Storage::fake('public');
        $admin = $this->tokenFor($this->admin());
        $companyId = User::where('email', 'kilima-studios@afriva.com')->value('company_id');

        // company_id is required for admin-created series.
        $this->as($admin)->postJson('/api/v1/admin/dramas', ['title' => 'No Owner'])->assertStatus(422);

        $res = $this->as($admin)->post('/api/v1/admin/dramas', [
            'title' => 'Admin Series', 'company_id' => $companyId, 'status' => 'published',
            'description' => "## Hadithi\n\nMaelezo **marefu**.",
            'poster' => \Illuminate\Http\UploadedFile::fake()->image('cover.jpg', 600, 800),
        ], ['Accept' => 'application/json'])->assertCreated()
            ->assertJsonPath('data.status', 'published')
            ->assertJsonPath('data.company.id', $companyId);
        $this->assertNotEmpty($res->json('data.poster_url'));
        $id = $res->json('data.id');

        // Episodes one by one, portrait and landscape; admin uploads are live at once.
        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/episodes", ['title' => 'Ep 1', 'video_url' => 'https://example.com/1.mp4', 'orientation' => 'portrait'])
            ->assertCreated()->assertJsonPath('data.number', 1)->assertJsonPath('data.review_status', 'approved');
        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/episodes", ['title' => 'Ep 2', 'video_url' => 'https://example.com/2.mp4', 'orientation' => 'landscape'])
            ->assertCreated()->assertJsonPath('data.number', 2)->assertJsonPath('data.orientation', 'landscape');
        $this->assertSame(2, (int) \App\Models\Drama::find($id)->total_episodes);
    }

    public function test_adding_an_episode_fills_an_empty_one_with_the_same_number(): void
    {
        $admin = $this->tokenFor($this->admin());
        $companyId = User::where('email', 'kilima-studios@afriva.com')->value('company_id');
        $id = $this->as($admin)->postJson('/api/v1/admin/dramas', ['title' => 'Placeholders', 'company_id' => $companyId])
            ->assertCreated()->json('data.id');
        // Episode 1 with no video (a placeholder, or a row left by a failed upload).
        $empty = $this->as($admin)->postJson("/api/v1/admin/dramas/$id/episodes", ['number' => 1, 'title' => 'Placeholder'])
            ->assertCreated()->json('data.id');

        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/episodes", ['number' => 1, 'title' => 'Real', 'video_url' => 'https://example.com/1.mp4'])
            ->assertCreated()->assertJsonPath('data.id', $empty)->assertJsonPath('data.title', 'Real');
        $this->assertSame(1, (int) \App\Models\Drama::find($id)->total_episodes);

        // A row whose upload never finished (video "uploading" on the host) is filled too.
        $stuck = \App\Models\Episode::create(['drama_id' => $id, 'number' => 2, 'title' => 'Stuck']);
        $stuck->forceFill(['bunny_video_id' => 'abc-123', 'video_status' => 'uploading'])->save();
        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/episodes", ['number' => 2, 'title' => 'Retry'])
            ->assertCreated()->assertJsonPath('data.id', $stuck->id);

        // An episode that already has a video is never overwritten.
        $this->as($admin)->postJson("/api/v1/admin/dramas/$id/episodes", ['number' => 1, 'video_url' => 'https://example.com/x.mp4'])
            ->assertStatus(422);
    }
}
