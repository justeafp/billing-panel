<?php

namespace Everest\Http\Requests\Api\Application\Ddos;

use Everest\Models\AdminRole;
use Everest\Http\Requests\Api\Application\ApplicationApiRequest;

class ViewDdosRequest extends ApplicationApiRequest
{
    public function permission(): string
    {
        return AdminRole::DDOS_READ;
    }
}
