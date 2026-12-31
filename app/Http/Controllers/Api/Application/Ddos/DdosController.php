<?php

namespace Everest\Http\Controllers\Api\Application\Ddos;

use Carbon\Carbon;
use Ramsey\Uuid\Uuid;
use Everest\Models\Setting;
use Everest\Models\DdosAttack;
use Everest\Services\Ddos\DdosWebhookService;
use Everest\Http\Controllers\Api\Application\ApplicationApiController;
use Everest\Http\Requests\Api\Application\Ddos\ViewDdosRequest;
use Everest\Http\Requests\Api\Application\Ddos\ManageDdosRequest;

class DdosController extends ApplicationApiController
{
    public function __construct(private DdosWebhookService $webhook)
    {
        parent::__construct();
    }

    public function index(ViewDdosRequest $request): array
    {
        $attacks = DdosAttack::query()->orderByDesc('started_at')->limit(150)->get();

        return [
            'attacks' => $attacks->map(fn (DdosAttack $a) => $this->present($a))->all(),
            'summary' => $this->summary(),
            'settings' => [
                'webhook_enabled' => $this->webhook->isRealtimeEnabled(),
                'webhook_url' => (string) config('modules.ddos.webhook_url', ''),
                'webhook_effective' => $this->webhook->url() !== '',
            ],
        ];
    }

    public function store(ManageDdosRequest $request): array
    {
        $data = $request->validate([
            'target' => 'required|string|max:191',
            'ip' => 'nullable|string|max:64',
            'vector' => 'nullable|string|max:64',
            'node_id' => 'nullable|integer',
            'started_at' => 'nullable|date',
            'ended_at' => 'nullable|date',
            'status' => 'nullable|in:running,finished',
            'peak_gbps' => 'nullable|numeric|min:0',
            'peak_mpps' => 'nullable|numeric|min:0',
            'peak_pps' => 'nullable|integer|min:0',
            'total_bytes' => 'nullable|integer|min:0',
            'mitigated' => 'nullable|boolean',
            'notes' => 'nullable|string',
        ]);

        $finished = ($data['status'] ?? 'running') === 'finished';
        $attack = DdosAttack::create([
            'uuid' => Uuid::uuid4()->toString(),
            'target' => $data['target'],
            'ip' => $data['ip'] ?? null,
            'vector' => $data['vector'] ?? 'UDP Flood',
            'node_id' => $data['node_id'] ?? null,
            'started_at' => isset($data['started_at']) ? Carbon::parse($data['started_at']) : now(),
            'ended_at' => $finished
                ? (isset($data['ended_at']) ? Carbon::parse($data['ended_at']) : now())
                : null,
            'peak_gbps' => $data['peak_gbps'] ?? 0,
            'peak_mpps' => $data['peak_mpps'] ?? 0,
            'peak_pps' => $data['peak_pps'] ?? 0,
            'total_bytes' => $data['total_bytes'] ?? 0,
            'mitigated' => $data['mitigated'] ?? true,
            'source' => 'manual',
            'notes' => $data['notes'] ?? null,
        ]);

        $webhook = $this->maybeNotifyRealtime($attack, $finished ? 'finished' : 'started');

        return [
            'attack' => $this->present($attack->fresh()),
            'summary' => $this->summary(),
            'webhook' => $webhook,
        ];
    }

    public function update(ManageDdosRequest $request, DdosAttack $attack): array
    {
        $data = $request->validate([
            'target' => 'sometimes|string|max:191',
            'ip' => 'nullable|string|max:64',
            'vector' => 'nullable|string|max:64',
            'node_id' => 'nullable|integer',
            'started_at' => 'nullable|date',
            'ended_at' => 'nullable|date',
            'status' => 'nullable|in:running,finished',
            'peak_gbps' => 'nullable|numeric|min:0',
            'peak_mpps' => 'nullable|numeric|min:0',
            'peak_pps' => 'nullable|integer|min:0',
            'total_bytes' => 'nullable|integer|min:0',
            'mitigated' => 'nullable|boolean',
            'notes' => 'nullable|string',
        ]);

        $wasRunning = $attack->isRunning();
        $becameFinished = false;

        if (array_key_exists('target', $data)) $attack->target = $data['target'];
        if (array_key_exists('ip', $data)) $attack->ip = $data['ip'];
        if (array_key_exists('vector', $data)) $attack->vector = $data['vector'] ?: 'UDP Flood';
        if (array_key_exists('node_id', $data)) $attack->node_id = $data['node_id'];
        if (array_key_exists('peak_gbps', $data)) $attack->peak_gbps = $data['peak_gbps'] ?? 0;
        if (array_key_exists('peak_mpps', $data)) $attack->peak_mpps = $data['peak_mpps'] ?? 0;
        if (array_key_exists('peak_pps', $data)) $attack->peak_pps = $data['peak_pps'] ?? 0;
        if (array_key_exists('total_bytes', $data)) $attack->total_bytes = $data['total_bytes'] ?? 0;
        if (array_key_exists('mitigated', $data)) $attack->mitigated = (bool) $data['mitigated'];
        if (array_key_exists('notes', $data)) $attack->notes = $data['notes'];
        if (array_key_exists('started_at', $data) && $data['started_at']) {
            $attack->started_at = Carbon::parse($data['started_at']);
        }
        if (array_key_exists('ended_at', $data)) {
            $attack->ended_at = $data['ended_at'] ? Carbon::parse($data['ended_at']) : null;
        }
        if (($data['status'] ?? null) === 'finished' && $attack->ended_at === null) {
            $attack->ended_at = now();
        }
        if (($data['status'] ?? null) === 'running') {
            $attack->ended_at = null;
        }

        $becameFinished = $wasRunning && $attack->ended_at !== null;
        $attack->save();

        $webhook = $this->maybeNotifyRealtime($attack, $becameFinished ? 'finished' : 'report');

        return [
            'attack' => $this->present($attack->fresh()),
            'summary' => $this->summary(),
            'webhook' => $webhook,
        ];
    }

    public function destroy(ManageDdosRequest $request, DdosAttack $attack): array
    {
        $attack->delete();

        return ['ok' => true, 'summary' => $this->summary()];
    }

    public function notify(ManageDdosRequest $request, DdosAttack $attack): array
    {
        try {
            $this->webhook->sendAttack($attack, 'report');

            return ['ok' => true, 'message' => 'Laporan serangan dikirim ke webhook.'];
        } catch (\Throwable $e) {
            return ['ok' => false, 'message' => $e->getMessage()];
        }
    }

    public function updateSettings(ManageDdosRequest $request): array
    {
        $data = $request->validate([
            'webhook_enabled' => 'sometimes|boolean',
            'webhook_url' => 'nullable|string|max:500',
        ]);

        if (array_key_exists('webhook_enabled', $data)) {
            Setting::set('settings::modules:ddos:webhook_enabled', $data['webhook_enabled'] ? '1' : '0');
        }
        if (array_key_exists('webhook_url', $data)) {
            Setting::set('settings::modules:ddos:webhook_url', trim((string) ($data['webhook_url'] ?? '')));
        }

        return [
            'ok' => true,
            'settings' => [
                'webhook_enabled' => $this->webhook->isRealtimeEnabled(),
                'webhook_url' => (string) config('modules.ddos.webhook_url', ''),
                'webhook_effective' => $this->webhook->url() !== '',
            ],
        ];
    }

    public function test(ManageDdosRequest $request): array
    {
        try {
            $this->webhook->sendTest();

            return ['ok' => true, 'message' => 'Pesan tes terkirim ke webhook.'];
        } catch (\Throwable $e) {
            return ['ok' => false, 'message' => $e->getMessage()];
        }
    }

    protected function maybeNotifyRealtime(DdosAttack $attack, string $event): array
    {
        if (!$this->webhook->isRealtimeEnabled()) {
            return ['sent' => false, 'message' => 'Notifikasi realtime webhook sedang nonaktif.'];
        }

        try {
            $this->webhook->sendAttack($attack, $event);

            return ['sent' => true, 'message' => 'Notifikasi realtime terkirim ke webhook.'];
        } catch (\Throwable $e) {
            return ['sent' => false, 'message' => $e->getMessage()];
        }
    }

    protected function present(DdosAttack $attack): array
    {
        $seconds = $attack->durationSeconds();

        return [
            'id' => $attack->id,
            'uuid' => $attack->uuid,
            'target' => $attack->target,
            'ip' => $attack->ip,
            'vector' => $attack->vector,
            'node_id' => $attack->node_id,
            'status' => $attack->isRunning() ? 'running' : 'finished',
            'started_at' => $attack->started_at?->toIso8601String(),
            'ended_at' => $attack->ended_at?->toIso8601String(),
            'duration_seconds' => $seconds,
            'duration_label' => $this->durationLabel($seconds),
            'peak_gbps' => round((float) $attack->peak_gbps, 2),
            'peak_mpps' => round((float) $attack->peak_mpps, 2),
            'peak_pps' => (int) $attack->peak_pps,
            'total_bytes' => (int) $attack->total_bytes,
            'mitigated' => (bool) $attack->mitigated,
            'source' => $attack->source,
            'notes' => $attack->notes,
            'created_at' => $attack->created_at?->toIso8601String(),
        ];
    }

    protected function durationLabel(int $seconds): string
    {
        if ($seconds < 60) return $seconds . ' dtk';
        if ($seconds < 3600) return floor($seconds / 60) . ' mnt ' . ($seconds % 60) . ' dtk';
        return floor($seconds / 3600) . ' jam ' . floor(($seconds % 3600) / 60) . ' mnt';
    }

    protected function summary(): array
    {
        $running = DdosAttack::whereNull('ended_at')->count();
        $finished = DdosAttack::whereNotNull('ended_at')->count();
        $today = DdosAttack::whereDate('started_at', now()->toDateString())->count();

        return [
            'running' => $running,
            'finished' => $finished,
            'total' => $running + $finished,
            'today' => $today,
            'peak_gbps' => round((float) DdosAttack::max('peak_gbps'), 2),
            'mitigated' => DdosAttack::where('mitigated', true)->count(),
        ];
    }
}
