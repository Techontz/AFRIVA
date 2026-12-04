<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

/**
 * - Long rich-text descriptions on dramas and episodes (website copy, AdSense content).
 * - Review workflow: studio submissions wait as `pending` until a super admin approves or rejects them.
 *   Dramas that are already published stay published.
 * - Rewarded-ad unlocks verified by AdMob server-side verification (SSV), one row per Google transaction.
 */
return new class extends Migration
{
    public function up(): void
    {
        Schema::table('dramas', function (Blueprint $table) {
            $table->longText('description')->nullable()->after('synopsis');
            $table->string('review_note', 1000)->nullable()->after('status');
            $table->timestamp('submitted_at')->nullable()->after('review_note');
            $table->timestamp('reviewed_at')->nullable()->after('submitted_at');
            $table->foreignId('reviewed_by')->nullable()->after('reviewed_at')->constrained('users')->nullOnDelete();
        });

        Schema::table('episodes', function (Blueprint $table) {
            $table->text('description')->nullable()->after('title');
        });

        Schema::create('ad_rewards', function (Blueprint $table) {
            $table->id();
            $table->string('transaction_id', 128)->unique();
            $table->foreignId('user_id')->nullable()->constrained()->cascadeOnDelete();
            $table->foreignId('episode_id')->nullable()->constrained()->nullOnDelete();
            $table->string('ad_unit', 64)->nullable();
            $table->string('reward_item', 64)->nullable();
            $table->integer('reward_amount')->default(0);
            // unlocked | already_unlocked | limit_reached | disabled | invalid
            $table->string('outcome', 20);
            $table->timestamps();
            $table->index(['user_id', 'created_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('ad_rewards');
        Schema::table('episodes', fn (Blueprint $table) => $table->dropColumn('description'));
        Schema::table('dramas', function (Blueprint $table) {
            $table->dropConstrainedForeignId('reviewed_by');
            $table->dropColumn(['description', 'review_note', 'submitted_at', 'reviewed_at']);
        });
    }
};
