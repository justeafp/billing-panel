<?php

use Illuminate\Database\Migrations\Migration;
use Illuminate\Database\Schema\Blueprint;
use Illuminate\Support\Facades\Schema;

return new class extends Migration
{
    public function up(): void
    {
        if (Schema::hasTable('ddos_attacks')) {
            return;
        }

        Schema::create('ddos_attacks', function (Blueprint $table) {
            $table->id();
            $table->uuid('uuid')->unique();
            $table->string('target');
            $table->string('ip', 64)->nullable();
            $table->string('vector', 64)->default('UDP Flood');
            $table->unsignedInteger('node_id')->nullable();
            $table->timestamp('started_at')->useCurrent();
            $table->timestamp('ended_at')->nullable();
            $table->decimal('peak_gbps', 10, 2)->default(0);
            $table->decimal('peak_mpps', 10, 2)->default(0);
            $table->unsignedBigInteger('peak_pps')->default(0);
            $table->unsignedBigInteger('total_bytes')->default(0);
            $table->boolean('mitigated')->default(true);
            $table->string('source', 32)->default('manual');
            $table->text('notes')->nullable();
            $table->timestamps();
            $table->index(['ended_at', 'started_at']);
        });
    }

    public function down(): void
    {
        Schema::dropIfExists('ddos_attacks');
    }
};
