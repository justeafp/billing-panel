<?php

namespace Everest\Console\Commands;

use Illuminate\Console\Command;
use Illuminate\Support\Facades\Http;
use Everest\Services\Updates\ChangelogService;

class NotifyUpdateCommand extends Command
{
    protected $signature = 'rensth:notify-update
        {--file= : Path to the changelog file (defaults to CHANGELOG.md).}
        {--webhook= : Discord webhook URL to post to (defaults to the configured one).}
        {--dry-run : Print the payload instead of sending it.}';

    protected $description = 'Post the newest CHANGELOG.md entry to the Discord update webhook.';

    public function handle(): int
    {
        $path = $this->option('file') ?: config('modules.updates.changelog');

        if (!is_string($path) || !is_file($path)) {
            $this->error("Changelog not found at {$path}.");

            return self::FAILURE;
        }

        $entry = (new ChangelogService())->latest((string) $path);

        if ($entry === null) {
            $this->error('No "## <date> - <title>" entry found in the changelog.');

            return self::FAILURE;
        }

        $title = $entry['title'];

        // Entries look like "2026-12-30 - Rcoin wallet and checkout fix".
        $date = $title;
        $topic = $title;
        if (str_contains($title, ' - ')) {
            [$date, $topic] = array_map('trim', explode(' - ', $title, 2));
        }

        // One embed field per changelog bullet keeps the message readable in
        // Discord instead of a single wall of text.
        $fields = [];
        $extra = [];

        foreach ($entry['items'] as $item) {
            [$lead, $rest] = $this->split($item);

            // Bullets without a bold lead read better as a plain list than as
            // fields all titled "Update".
            if ($lead === '' || count($fields) >= 25) {
                $extra[] = '• ' . $item;

                continue;
            }

            $fields[] = [
                'name' => mb_substr($this->emoji($lead) . ' ' . $lead, 0, 256),
                'value' => mb_substr($rest, 0, 1024),
                'inline' => false,
            ];
        }

        $description = $fields === []
            ? "Ringkasan update:\n" . implode("\n", $extra)
            : 'Update terbaru untuk panel Rensth. Rincian setiap perubahan ada di bawah.';

        if ($fields !== [] && $extra !== []) {
            $description .= "\n" . mb_substr(implode("\n", $extra), 0, 1200);
        }

        $links = sprintf(
            '[Panel](%s) · [Changelog](%s/blob/main/CHANGELOG.md)',
            rtrim((string) config('app.url'), '/'),
            rtrim((string) config('modules.updates.repository'), '/'),
        );

        $fields[] = ['name' => '🔗 Tautan', 'value' => mb_substr($links, 0, 1024), 'inline' => false];

        $payload = [
            'username' => 'Rensth Updates',
            'embeds' => [[
                'title' => mb_substr('🚀 ' . $topic, 0, 250),
                'url' => config('modules.updates.repository'),
                'description' => $description,
                'color' => 0xdc2626,
                'fields' => $fields,
                'timestamp' => now()->toIso8601String(),
                'footer' => ['text' => 'Rensth Panel · ' . $date . ' · CHANGELOG.md'],
            ]],
        ];

        if ($this->option('dry-run')) {
            $this->line(json_encode($payload, JSON_PRETTY_PRINT | JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE));

            return self::SUCCESS;
        }

        $url = $this->webhookUrl();

        if ($url === '') {
            $this->error('No webhook URL configured. Set UPDATE_WEBHOOK_URL or pass --webhook=.');

            return self::FAILURE;
        }

        $response = Http::asJson()->post($url, $payload);

        if (!$response->successful()) {
            $this->error("Discord rejected the webhook ({$response->status()}): {$response->body()}");

            return self::FAILURE;
        }

        $this->info("Sent \"{$title}\" to the update webhook.");

        return self::SUCCESS;
    }

    /**
     * Split a changelog bullet like "**Rcoin wallet**: every account now has…"
     * into its bold lead and the remaining text.
     *
     * @return array{0: string, 1: string}
     */
    private function split(string $item): array
    {
        if (preg_match('/^\*\*(.+?)\*\*\s*[:\-–]\s*(.+)$/su', $item, $matches)) {
            return [trim($matches[1]), trim($matches[2])];
        }

        return ['', $item];
    }

    /**
     * A small emoji hint based on the keywords in the bullet.
     */
    private function emoji(string $item): string
    {
        $text = mb_strtolower($item);

        $map = [
            '🪙' => ['rcoin', 'saldo', 'dompet', 'wallet', 'top up', 'topup'],
            '💳' => ['checkout', 'qris', 'pembayaran', 'payment', 'stripe'],
            '⏱️' => ['per jam', 'hourly', 'jam'],
            '🏷️' => ['diskon', 'discount', 'harga', 'price'],
            '📊' => ['dashboard', 'statistik', 'stats', 'cpu', 'memory'],
            '🌐' => ['terjemahan', 'translation', 'bahasa', 'language'],
            '🧭' => ['admin', 'menu', 'navigasi'],
            '🛠️' => ['perbaikan', 'fix', 'memperbaiki'],
        ];

        foreach ($map as $emoji => $keywords) {
            foreach ($keywords as $keyword) {
                if (str_contains($text, $keyword)) {
                    return $emoji;
                }
            }
        }

        return '✨';
    }

    private function webhookUrl(): string
    {
        $url = $this->option('webhook') ?: config('modules.updates.discord_webhook');
        $url = trim((string) $url);

        // Discord's "/github" suffix expects GitHub's payload format; we send a native
        // embed, so strip it when someone pastes the GitHub-flavoured URL.
        if (str_ends_with($url, '/github')) {
            $url = substr($url, 0, -strlen('/github'));
        }

        return $url;
    }
}
