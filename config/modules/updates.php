<?php

return [
    /*
     * Discord webhook used to publish the changelog entry of each update.
     *
     * The URL is a secret, so it lives in .env as UPDATE_WEBHOOK_URL (which is
     * gitignored) and is never committed to the repository.
     */
    'discord_webhook' => env('UPDATE_WEBHOOK_URL', ''),

    /*
     * Where the update list lives. Each update is a "## <date> - <title>" section with
     * bullet points; the notifier sends the newest section.
     */
    'changelog' => base_path('CHANGELOG.md'),

    /*
     * Repository the updates are committed to, linked from the Discord embed.
     */
    'repository' => env('UPDATE_REPOSITORY', 'https://github.com/justeafp/billing-panel'),
];
