import { FormEvent, useCallback, useEffect, useState } from 'react';
import classNames from 'classnames';
import AdminContentBlock from '@/elements/AdminContentBlock';
import TitledGreyBox from '@/elements/TitledGreyBox';
import FlashMessageRender from '@/elements/FlashMessageRender';
import { Button } from '@/elements/button';
import Input from '@/elements/Input';
import Spinner from '@/elements/Spinner';
import useFlash from '@/plugins/useFlash';
import {
    DdosAttack,
    DdosPayload,
    createAttack,
    deleteAttack,
    getDdos,
    notifyAttack,
    saveDdosSettings,
    testDdosWebhook,
    updateAttack,
} from '@/api/routes/admin/ddos';
import {
    ArrowPathIcon,
    BoltIcon,
    CheckCircleIcon,
    PaperAirplaneIcon,
    PlayIcon,
    PlusIcon,
    ShieldCheckIcon,
    TrashIcon,
} from '@heroicons/react/24/outline';

const fmtDate = (value?: string | null) => {
    if (!value) return '-';

    return new Date(value).toLocaleString('id-ID', { dateStyle: 'medium', timeStyle: 'short' });
};

const StatCard = ({ label, value, accent }: { label: string; value: string | number; accent?: string }) => (
    <div className={'glass rounded-2xl p-4'}>
        <p className={'text-xs uppercase tracking-wide text-neutral-400'}>{label}</p>
        <p className={classNames('mt-1 font-header text-2xl font-semibold', accent ?? 'text-neutral-50')}>{value}</p>
    </div>
);

export default () => {
    const FLASH_KEY = 'admin:ddos';
    const { addFlash, clearFlashes, clearAndAddHttpError } = useFlash();

    const [data, setData] = useState<DdosPayload | null>(null);
    const [loading, setLoading] = useState(true);
    const [busy, setBusy] = useState<string | null>(null);

    const [webhookEnabled, setWebhookEnabled] = useState(false);
    const [webhookUrl, setWebhookUrl] = useState('');

    const [target, setTarget] = useState('');
    const [ip, setIp] = useState('');
    const [vector, setVector] = useState('UDP Flood');
    const [status, setStatus] = useState<'running' | 'finished'>('running');
    const [peakGbps, setPeakGbps] = useState('1.5');
    const [peakMpps, setPeakMpps] = useState('0.5');
    const [notes, setNotes] = useState('');

    const applyPayload = useCallback((payload: DdosPayload) => {
        setData(payload);
        setWebhookEnabled(payload.settings.webhook_enabled);
        setWebhookUrl(payload.settings.webhook_url || '');
    }, []);

    const load = useCallback(() => {
        setLoading(true);
        getDdos()
            .then(applyPayload)
            .catch(error => clearAndAddHttpError({ key: FLASH_KEY, error }))
            .then(() => setLoading(false));
    }, []);

    useEffect(() => {
        clearFlashes(FLASH_KEY);
        load();
    }, []);

    const saveSettings = () => {
        setBusy('settings');
        clearFlashes(FLASH_KEY);
        saveDdosSettings({ webhook_enabled: webhookEnabled, webhook_url: webhookUrl.trim() })
            .then(() => {
                addFlash({ key: FLASH_KEY, type: 'success', message: 'Pengaturan webhook DDoS disimpan.' });
                load();
            })
            .catch(error => clearAndAddHttpError({ key: FLASH_KEY, error }))
            .then(() => setBusy(null));
    };

    const sendTest = () => {
        setBusy('test');
        testDdosWebhook()
            .then(result => {
                addFlash({
                    key: FLASH_KEY,
                    type: result.ok ? 'success' : 'error',
                    message: result.message || 'Selesai.',
                });
            })
            .catch(error => clearAndAddHttpError({ key: FLASH_KEY, error }))
            .then(() => setBusy(null));
    };

    const submitAttack = (event: FormEvent) => {
        event.preventDefault();
        if (!target.trim()) {
            addFlash({ key: FLASH_KEY, type: 'error', message: 'Target wajib diisi.' });
            return;
        }

        setBusy('create');
        clearFlashes(FLASH_KEY);
        createAttack({
            target: target.trim(),
            ip: ip.trim() || null,
            vector: vector.trim() || 'UDP Flood',
            status,
            peak_gbps: Number(peakGbps) || 0,
            peak_mpps: Number(peakMpps) || 0,
            notes: notes.trim() || null,
        })
            .then(result => {
                applyPayload(result);
                addFlash({
                    key: FLASH_KEY,
                    type: 'success',
                    message: `Serangan dicatat. ${result.webhook?.message ?? ''}`.trim(),
                });
                setTarget('');
                setIp('');
                setNotes('');
            })
            .catch(error => clearAndAddHttpError({ key: FLASH_KEY, error }))
            .then(() => setBusy(null));
    };

    const finishAttack = (attack: DdosAttack) => {
        setBusy(`finish-${attack.id}`);
        clearFlashes(FLASH_KEY);
        updateAttack(attack.id, { status: 'finished' })
            .then(result => {
                setData(current => (current ? { ...current, attacks: result.attacks ?? current.attacks, summary: result.summary } : current));
                addFlash({
                    key: FLASH_KEY,
                    type: 'success',
                    message: `Serangan #${attack.id} ditandai selesai. ${result.webhook?.message ?? ''}`.trim(),
                });
                load();
            })
            .catch(error => clearAndAddHttpError({ key: FLASH_KEY, error }))
            .then(() => setBusy(null));
    };

    const sendAttack = (attack: DdosAttack) => {
        setBusy(`notify-${attack.id}`);
        clearFlashes(FLASH_KEY);
        notifyAttack(attack.id)
            .then(result => {
                addFlash({
                    key: FLASH_KEY,
                    type: result.ok ? 'success' : 'error',
                    message: result.message || 'Selesai.',
                });
            })
            .catch(error => clearAndAddHttpError({ key: FLASH_KEY, error }))
            .then(() => setBusy(null));
    };

    const removeAttack = (attack: DdosAttack) => {
        if (!window.confirm(`Hapus catatan serangan #${attack.id} (${attack.target})?`)) return;
        setBusy(`delete-${attack.id}`);
        clearFlashes(FLASH_KEY);
        deleteAttack(attack.id)
            .then(() => {
                addFlash({ key: FLASH_KEY, type: 'success', message: 'Catatan serangan dihapus.' });
                load();
            })
            .catch(error => clearAndAddHttpError({ key: FLASH_KEY, error }))
            .then(() => setBusy(null));
    };

    if (!data && loading) {
        return <Spinner centered size={Spinner.Size.LARGE} />;
    }

    const summary = data?.summary;

    return (
        <AdminContentBlock title={'DDoS'}>
            <FlashMessageRender byKey={FLASH_KEY} className={'mb-4'} />
            <div className={'mb-6 flex flex-wrap items-end justify-between gap-3'}>
                <div>
                    <span className={'r-eyebrow'}>Keamanan</span>
                    <h1 className={'mt-2 font-header text-2xl font-semibold tracking-tight text-neutral-50'}>
                        DDoS Monitor
                    </h1>
                    <p className={'mt-1 text-sm text-neutral-500'}>
                        Catat serangan DDoS yang berjalan dan selesai, lalu kirim notifikasi realtime ke webhook Discord dari
                        menu admin ini. Halaman publik <code className={'text-neutral-400'}>/ddos</code> hanya menampilkan
                        rekapan.
                    </p>
                </div>
                <Button type={'button'} variant={Button.Variants.Secondary} onClick={load} loading={loading}>
                    <ArrowPathIcon className={'h-4 w-4'} /> Muat ulang
                </Button>
            </div>

            {summary && (
                <div className={'mb-6 grid gap-4 sm:grid-cols-2 xl:grid-cols-6'}>
                    <StatCard label={'Sedang berjalan'} value={summary.running} accent={'text-red-400'} />
                    <StatCard label={'Selesai'} value={summary.finished} accent={'text-green-400'} />
                    <StatCard label={'Total'} value={summary.total} />
                    <StatCard label={'Hari ini'} value={summary.today} />
                    <StatCard label={'Puncak'} value={`${summary.peak_gbps} Gbps`} accent={'text-theme-primary'} />
                    <StatCard label={'Termitigasi'} value={summary.mitigated} />
                </div>
            )}

            <div className={'mb-6 grid gap-6 xl:grid-cols-2'}>
                <TitledGreyBox title={'Notifikasi Webhook Realtime'} icon={PaperAirplaneIcon}>
                    <div className={'space-y-4'}>
                        <div className={'flex flex-wrap items-center justify-between gap-3'}>
                            <div>
                                <p className={'text-sm font-medium text-neutral-100'}>Kirim otomatis ke Discord saat ada serangan</p>
                                <p className={'mt-0.5 text-xs text-neutral-400'}>
                                    Hanya berlaku untuk aksi dari menu admin ini (mulai / selesai / kirim manual). Landing
                                    page tidak pernah mengirim webhook.
                                </p>
                            </div>
                            <button
                                type={'button'}
                                onClick={() => setWebhookEnabled(v => !v)}
                                className={classNames(
                                    'relative h-7 w-12 shrink-0 rounded-full transition-colors',
                                    webhookEnabled ? 'bg-theme-primary' : 'bg-white/10',
                                )}
                                aria-pressed={webhookEnabled}
                            >
                                <span
                                    className={classNames(
                                        'absolute top-1 h-5 w-5 rounded-full bg-white shadow transition-all',
                                        webhookEnabled ? 'left-6' : 'left-1',
                                    )}
                                />
                            </button>
                        </div>
                        <div>
                            <label className={'mb-1 block text-xs uppercase tracking-wide text-neutral-400'}>
                                URL webhook khusus DDoS (opsional)
                            </label>
                            <Input
                                value={webhookUrl}
                                onChange={e => setWebhookUrl(e.currentTarget.value)}
                                placeholder={'Kosongkan untuk memakai webhook update panel'}
                            />
                            <p className={'mt-1 text-xs text-neutral-500'}>
                                {data?.settings.webhook_effective
                                    ? 'Webhook tujuan sudah terkonfigurasi.'
                                    : 'Belum ada URL webhook — isi kolom ini atau atur UPDATE_WEBHOOK_URL di .env.'}
                            </p>
                        </div>
                        <div className={'flex flex-wrap gap-2'}>
                            <Button type={'button'} onClick={saveSettings} loading={busy === 'settings'}>
                                Simpan Pengaturan
                            </Button>
                            <Button
                                type={'button'}
                                variant={Button.Variants.Secondary}
                                onClick={sendTest}
                                loading={busy === 'test'}
                            >
                                Kirim Tes ke Webhook
                            </Button>
                        </div>
                    </div>
                </TitledGreyBox>

                <TitledGreyBox title={'Catat Serangan (Test)'} icon={ShieldCheckIcon}>
                    <form onSubmit={submitAttack} className={'space-y-3'}>
                        <div className={'grid gap-3 sm:grid-cols-2'}>
                            <div>
                                <label className={'mb-1 block text-xs uppercase tracking-wide text-neutral-400'}>Target</label>
                                <Input
                                    value={target}
                                    onChange={e => setTarget(e.currentTarget.value)}
                                    placeholder={'contoh: play.example.com'}
                                />
                            </div>
                            <div>
                                <label className={'mb-1 block text-xs uppercase tracking-wide text-neutral-400'}>IP</label>
                                <Input value={ip} onChange={e => setIp(e.currentTarget.value)} placeholder={'opsional'} />
                            </div>
                            <div>
                                <label className={'mb-1 block text-xs uppercase tracking-wide text-neutral-400'}>Vektor</label>
                                <Input value={vector} onChange={e => setVector(e.currentTarget.value)} placeholder={'UDP Flood'} />
                            </div>
                            <div>
                                <label className={'mb-1 block text-xs uppercase tracking-wide text-neutral-400'}>Status</label>
                                <select
                                    value={status}
                                    onChange={e => setStatus(e.currentTarget.value as 'running' | 'finished')}
                                    className={
                                        'w-full rounded-lg border border-white/10 bg-black/40 px-3 py-2 text-sm text-neutral-100 focus:border-theme-primary/50 focus:outline-none'
                                    }
                                >
                                    <option value={'running'}>Berjalan</option>
                                    <option value={'finished'}>Selesai</option>
                                </select>
                            </div>
                            <div>
                                <label className={'mb-1 block text-xs uppercase tracking-wide text-neutral-400'}>Puncak (Gbps)</label>
                                <Input value={peakGbps} onChange={e => setPeakGbps(e.currentTarget.value)} type={'number'} step={'0.01'} />
                            </div>
                            <div>
                                <label className={'mb-1 block text-xs uppercase tracking-wide text-neutral-400'}>Puncak (Mpps)</label>
                                <Input value={peakMpps} onChange={e => setPeakMpps(e.currentTarget.value)} type={'number'} step={'0.01'} />
                            </div>
                        </div>
                        <div>
                            <label className={'mb-1 block text-xs uppercase tracking-wide text-neutral-400'}>Catatan</label>
                            <Input value={notes} onChange={e => setNotes(e.currentTarget.value)} placeholder={'opsional'} />
                        </div>
                        <Button type={'submit'} loading={busy === 'create'}>
                            <PlusIcon className={'h-4 w-4'} /> Catat Serangan
                        </Button>
                    </form>
                </TitledGreyBox>
            </div>

            <div className={'glass overflow-hidden rounded-2xl'}>
                <div className={'border-b border-white/10 p-4'}>
                    <h2 className={'flex items-center gap-2 font-header text-lg font-semibold text-neutral-50'}>
                        <BoltIcon className={'h-5 w-5 text-theme-primary'} /> Daftar Serangan
                    </h2>
                </div>
                <div className={'overflow-x-auto'}>
                    <table className={'w-full text-left text-sm'}>
                        <thead className={'bg-white/5 text-xs uppercase tracking-wide text-neutral-400'}>
                            <tr>
                                <th className={'px-4 py-3'}>Status</th>
                                <th className={'px-4 py-3'}>Target</th>
                                <th className={'px-4 py-3'}>Vektor</th>
                                <th className={'px-4 py-3'}>Mulai</th>
                                <th className={'px-4 py-3'}>Durasi</th>
                                <th className={'px-4 py-3'}>Puncak</th>
                                <th className={'px-4 py-3 text-right'}>Aksi</th>
                            </tr>
                        </thead>
                        <tbody>
                            {(data?.attacks ?? []).length === 0 && (
                                <tr>
                                    <td colSpan={7} className={'px-4 py-10 text-center text-neutral-500'}>
                                        Belum ada serangan tercatat. Tambahkan lewat formulir di atas untuk testing.
                                    </td>
                                </tr>
                            )}
                            {(data?.attacks ?? []).map(attack => (
                                <tr key={attack.id} className={'border-t border-white/10'}>
                                    <td className={'px-4 py-3'}>
                                        <span
                                            className={classNames(
                                                'inline-flex items-center gap-1 rounded-full px-2 py-0.5 text-xs font-semibold',
                                                attack.status === 'running'
                                                    ? 'bg-red-500/15 text-red-300'
                                                    : 'bg-green-500/15 text-green-300',
                                            )}
                                        >
                                            {attack.status === 'running' ? 'Berjalan' : 'Selesai'}
                                        </span>
                                    </td>
                                    <td className={'px-4 py-3'}>
                                        <div className={'font-medium text-neutral-100'}>{attack.target}</div>
                                        {attack.ip && <div className={'font-mono text-xs text-neutral-500'}>{attack.ip}</div>}
                                    </td>
                                    <td className={'px-4 py-3 text-neutral-300'}>{attack.vector}</td>
                                    <td className={'px-4 py-3 text-xs text-neutral-400'}>{fmtDate(attack.started_at)}</td>
                                    <td className={'px-4 py-3 text-neutral-300'}>{attack.duration_label}</td>
                                    <td className={'px-4 py-3 text-neutral-300'}>
                                        {attack.peak_gbps} Gbps
                                        <span className={'ml-1 text-xs text-neutral-500'}>({attack.peak_mpps} Mpps)</span>
                                    </td>
                                    <td className={'px-4 py-3'}>
                                        <div className={'flex justify-end gap-1.5'}>
                                            {attack.status === 'running' && (
                                                <button
                                                    type={'button'}
                                                    onClick={() => finishAttack(attack)}
                                                    disabled={busy === `finish-${attack.id}`}
                                                    title={'Tandai selesai'}
                                                    className={'rounded-lg border border-green-500/30 bg-green-500/10 p-2 text-green-300 hover:bg-green-500/20 disabled:opacity-50'}
                                                >
                                                    <CheckCircleIcon className={'h-4 w-4'} />
                                                </button>
                                            )}
                                            <button
                                                type={'button'}
                                                onClick={() => sendAttack(attack)}
                                                disabled={busy === `notify-${attack.id}`}
                                                title={'Kirim ke webhook'}
                                                className={'rounded-lg border border-blue-500/30 bg-blue-500/10 p-2 text-blue-300 hover:bg-blue-500/20 disabled:opacity-50'}
                                            >
                                                <PaperAirplaneIcon className={'h-4 w-4'} />
                                            </button>
                                            <button
                                                type={'button'}
                                                onClick={() => removeAttack(attack)}
                                                disabled={busy === `delete-${attack.id}`}
                                                title={'Hapus'}
                                                className={'rounded-lg border border-red-500/30 bg-red-500/10 p-2 text-red-300 hover:bg-red-500/20 disabled:opacity-50'}
                                            >
                                                <TrashIcon className={'h-4 w-4'} />
                                            </button>
                                        </div>
                                    </td>
                                </tr>
                            ))}
                        </tbody>
                    </table>
                </div>
            </div>
        </AdminContentBlock>
    );
};
