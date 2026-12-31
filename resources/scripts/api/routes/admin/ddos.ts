import http from '@/api/http';

export interface DdosAttack {
    id: number;
    uuid: string;
    target: string;
    ip: string | null;
    vector: string;
    node_id: number | null;
    status: 'running' | 'finished';
    started_at: string;
    ended_at: string | null;
    duration_seconds: number;
    duration_label: string;
    peak_gbps: number;
    peak_mpps: number;
    peak_pps: number;
    total_bytes: number;
    mitigated: boolean;
    source: string;
    notes: string | null;
    created_at: string;
}

export interface DdosSummary {
    running: number;
    finished: number;
    total: number;
    today: number;
    peak_gbps: number;
    mitigated: number;
}

export interface DdosSettings {
    webhook_enabled: boolean;
    webhook_url: string;
    webhook_effective: boolean;
}

export interface DdosPayload {
    attacks: DdosAttack[];
    summary: DdosSummary;
    settings: DdosSettings;
}

export interface DdosActionResult {
    ok: boolean;
    message?: string;
}

export const getDdos = async (): Promise<DdosPayload> => {
    const { data } = await http.get('/api/application/ddos');

    return data as DdosPayload;
};

export const createAttack = async (values: Record<string, any>): Promise<DdosPayload & { webhook?: DdosActionResult }> => {
    const { data } = await http.post('/api/application/ddos', values);

    return data;
};

export const updateAttack = async (id: number, values: Record<string, any>) => {
    const { data } = await http.patch(`/api/application/ddos/${id}`, values);

    return data;
};

export const deleteAttack = async (id: number) => {
    const { data } = await http.delete(`/api/application/ddos/${id}`);

    return data;
};

export const notifyAttack = async (id: number): Promise<DdosActionResult> => {
    const { data } = await http.post(`/api/application/ddos/${id}/notify`);

    return data as DdosActionResult;
};

export const saveDdosSettings = async (values: { webhook_enabled: boolean; webhook_url: string }) => {
    const { data } = await http.put('/api/application/ddos/settings', values);

    return data;
};

export const testDdosWebhook = async (): Promise<DdosActionResult> => {
    const { data } = await http.post('/api/application/ddos/test');

    return data as DdosActionResult;
};
