<?php

namespace Everest\Models;

use Carbon\Carbon;

/**
 * @property int $id
 * @property string $uuid
 * @property string $target
 * @property string|null $ip
 * @property string $vector
 * @property int|null $node_id
 * @property Carbon $started_at
 * @property Carbon|null $ended_at
 * @property float $peak_gbps
 * @property float $peak_mpps
 * @property int $peak_pps
 * @property int $total_bytes
 * @property bool $mitigated
 * @property string $source
 * @property string|null $notes
 */
class DdosAttack extends Model
{
    protected $table = 'ddos_attacks';

    protected $fillable = [
        'uuid', 'target', 'ip', 'vector', 'node_id', 'started_at', 'ended_at',
        'peak_gbps', 'peak_mpps', 'peak_pps', 'total_bytes', 'mitigated', 'source', 'notes',
    ];

    protected $casts = [
        'started_at' => 'datetime',
        'ended_at' => 'datetime',
        'peak_gbps' => 'float',
        'peak_mpps' => 'float',
        'peak_pps' => 'integer',
        'total_bytes' => 'integer',
        'mitigated' => 'boolean',
    ];

    public function isRunning(): bool
    {
        return $this->ended_at === null;
    }

    public function durationSeconds(): int
    {
        $end = $this->ended_at ?? now();

        return max(0, $this->started_at->diffInSeconds($end, true));
    }
}
