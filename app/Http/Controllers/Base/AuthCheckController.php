<?php

namespace Everest\Http\Controllers\Base;

use Illuminate\Http\Response;
use Everest\Http\Controllers\Controller;
use Illuminate\Support\Facades\Auth;

/**
 * Lightweight session probe used by nginx (auth_request) to decide whether
 * the root path should show the dashboard or the public landing page.
 */
class AuthCheckController extends Controller
{
    public function __invoke(): Response
    {
        return Auth::check()
            ? response('ok', 200)
            : response('no', 401);
    }
}
