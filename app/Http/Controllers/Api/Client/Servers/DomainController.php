<?php

namespace Everest\Http\Controllers\Api\Client\Servers;

use Everest\Models\Server;
use Everest\Http\Controllers\Api\Client\ClientApiController;
use Everest\Http\Requests\Api\Client\Servers\DomainCheckRequest;

class DomainController extends ClientApiController
{
    /**
     * Returns the DNS records a customer needs to add on their own DNS provider
     * (for example Cloudflare) so their domain points at this server.
     */
    public function show(DomainCheckRequest $request, Server $server): array
    {
        return $this->payload($server);
    }

    /**
     * Checks the live DNS for the configured domain and returns whether the
     * A records and the verification TXT record have propagated.
     */
    public function check(DomainCheckRequest $request, Server $server): array
    {
        $payload = $this->payload($server);
        $domain = $payload['domain'];

        $aRecords = [];
        $txtRecords = [];

        if ($domain !== '') {
            $a = @dns_get_record($domain, DNS_A) ?: [];
            $www = @dns_get_record('www.' . $domain, DNS_A) ?: [];
            foreach (array_merge($a, $www) as $record) {
                if (!empty($record['ip'])) {
                    $aRecords[] = $record['ip'];
                }
            }
            $aRecords = array_values(array_unique($aRecords));

            $txt = @dns_get_record($payload['txt_name'], DNS_TXT) ?: [];
            foreach ($txt as $record) {
                if (!empty($record['txt'])) {
                    $txtRecords[] = trim($record['txt'], "\"");
                }
            }
        }

        $payload['check'] = [
            'a_records' => $aRecords,
            'a_ok' => $domain !== '' && $payload['expected_ip'] !== ''
                ? in_array($payload['expected_ip'], $aRecords, true)
                : count($aRecords) > 0,
            'txt_records' => $txtRecords,
            'txt_ok' => in_array($payload['txt_value'], $txtRecords, true),
            'checked_at' => now()->toIso8601String(),
        ];

        return $payload;
    }

    protected function payload(Server $server): array
    {
        $variable = $server->variables()->where('env_variable', 'DOMAIN')->first();
        $domain = strtolower(trim((string) ($variable?->server_value ?: $variable?->default_value ?: '')));
        if ($domain === 'example.com') {
            $domain = 'example.com';
        }

        $allocation = $server->allocation ?: $server->allocations()->first();
        $ip = $allocation?->ip_alias ?: $allocation?->ip ?: $server->node?->fqdn ?: '';
        $port = $allocation?->port ?? 80;

        $txtValue = 'rensth-verify=' . substr(
            hash_hmac('sha256', $server->uuid, (string) config('app.key')),
            0,
            24
        );
        $txtName = $domain !== '' ? '_rensth.' . $domain : '_rensth';

        $records = [];
        if ($domain !== '') {
            $records[] = ['type' => 'A', 'name' => '@', 'value' => $ip, 'proxied' => false];
            $records[] = ['type' => 'A', 'name' => 'www', 'value' => $ip, 'proxied' => false];
            $records[] = ['type' => 'TXT', 'name' => $txtName, 'value' => $txtValue, 'proxied' => false];
        }

        return [
            'domain' => $domain,
            'port' => $port,
            'expected_ip' => $ip,
            'txt_name' => $txtName,
            'txt_value' => $txtValue,
            'records' => $records,
            'website_url' => $domain !== '' ? 'http://' . $domain . ($port == 80 ? '' : ':' . $port) : null,
        ];
    }
}
