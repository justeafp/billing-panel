<?php

namespace Everest\Services\Ddos;

use Everest\Models\DdosAttack;
use Illuminate\Support\Facades\Http;
use Everest\Exceptions\DisplayException;

class DdosWebhookService
{
    public function url(): string
    {
        $url = config('modules.ddos.webhook_url');
        if (is_string($url) && trim($url) !== '') {
            return trim($url);
        }

        return (string) config('modules.updates.discord_webhook', '');
    }

    public function isRealtimeEnabled(): bool
    {
        return (bool) config('modules.ddos.webhook_enabled', false);
    }

    /**
     * Send the Discord embed for an attack. $event is one of: started, finished, report, test.
     */
    public function sendAttack(DdosAttack $attack, string $event = 'report'): void
    {
        $titles = [
            'started' => '🛡️ Serangan DDoS sedang berjalan',
            'finished' => '✅ Serangan DDoS selesai ditangani',
            'report' => '📡 Laporan serangan DDoS',
        ];
        $colors = [
            'started' => 0xff4444,
            'finished' => 0x22c55e,
            'report' => 0x3b82f6,
        ];

        $duration = $this->formatDuration($attack->durationSeconds());
        $status = $attack->isRunning() ? 'Berjalan' : 'Selesai';

        $this->post([
            'embeds' => [[
                'title' => $titles[$event] ?? $titles['report'],
                'color' => $colors[$event] ?? $colors['report'],
                'timestamp' => now()->toIso8601String(),
                'fields' => [
                    ['name' => 'Target', 'value' => $attack->target . ($attack->ip ? " ({$attack->ip})" : ''), 'inline' => true],
                    ['name' => 'Status', 'value' => $status, 'inline' => true],
                    ['name' => 'Vektor', 'value' => $attack->vector ?: '-', 'inline' => true],
                    ['name' => 'Mulai', 'value' => $attack->started_at->toDateTimeString(), 'inline' => true],
                    ['name' => 'Durasi', 'value' => $duration, 'inline' => true],
                    ['name' => 'Puncak', 'value' => rtrim(rtrim(number_format($attack->peak_gbps, 2, '.', ''), '0'), '.') . ' Gbps', 'inline' => true],
                    ['name' => 'Paket', 'value' => rtrim(rtrim(number_format($attack->peak_mpps, 2, '.', ''), '0'), '.') . ' Mpps', 'inline' => true],
                    ['name' => 'Mitigasi', 'value' => $attack->mitigated ? 'Aktif (diserap)' : 'Tidak', 'inline' => true],
                ],
                'footer' => ['text' => 'Rensth DDoS Monitor'],
            ]],
        ]);
    }

    public function sendTest(): void
    {
        $this->post([
            'embeds' => [[
                'title' => '🧪 Tes webhook DDoS',
                'description' => 'Koneksi webhook DDoS dari panel Rensth berhasil.',
                'color' => 0x3b82f6,
                'timestamp' => now()->toIso8601String(),
                'footer' => ['text' => 'Rensth DDoS Monitor'],
            ]],
        ]);
    }

    protected function post(array $payload): void
    {
        $url = $this->url();

        if ($url === '') {
            throw new DisplayException('URL webhook Discord belum diatur untuk modul DDoS.');
        }

        try {
            $response = Http::timeout(10)->post($url, $payload);
        } catch (\Throwable $e) {
            throw new DisplayException('Gagal mengirim webhook DDoS: ' . $e->getMessage());
        }

        if (!$response->successful()) {
            throw new DisplayException('Webhook DDoS menolak request (HTTP ' . $response->status() . ').');
        }
    }

    protected function formatDuration(int $seconds): string
    {
        if ($seconds < 60) {
            return $seconds . ' detik';
        }
        if ($seconds < 3600) {
            return floor($seconds / 60) . ' menit ' . ($seconds % 60) . ' detik';
        }

        return floor($seconds / 3600) . ' jam ' . floor(($seconds % 3600) / 60) . ' menit';
    }
}
