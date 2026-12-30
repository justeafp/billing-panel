<?php

return [
    /*
     * Discord webhook used to publish the changelog entry of each update.
     *
     * The URL is a secret: anyone who has it can post to the channel. It is committed here
     * on request so the same channel is used everywhere; rotate it in Discord if the repo
     * is ever made public or the URL leaks.
     *
     * Discord's "/github" suffix expects GitHub's payload format, so we post to the base
     * webhook URL with a native embed instead.
     */
    'discord_webhook' => env(
        'UPDATE_WEBHOOK_URL',
        'WEBHOOK_URL_DIHAPUS',
    ),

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
