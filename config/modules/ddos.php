<?php

return [
    /*
     * Enable realtime DDoS webhook notifications. This is used only from the
     * admin DDoS menu; the public landing page only shows a recap.
     */
    'webhook_enabled' => env('DDOS_WEBHOOK_ENABLED', false),

    /*
     * Optional override for the Discord webhook URL. When empty the panel uses
     * the update webhook (UPDATE_WEBHOOK_URL).
     */
    'webhook_url' => env('DDOS_WEBHOOK_URL', ''),
];
