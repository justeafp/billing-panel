import { FormEvent, useEffect, useMemo, useState } from 'react';
import { Link } from 'react-router-dom';
import TitledGreyBox from '@/elements/TitledGreyBox';
import Spinner from '@/elements/Spinner';
import { ServerError } from '@/elements/ScreenBlock';
import { httpErrorToHuman } from '@/api/http';
import http from '@/api/http';
import { ServerContext } from '@/state/server';
import Input from '@/elements/Input';
import { Button } from '@/elements/button';
import FlashMessageRender from '@/elements/FlashMessageRender';
import VariableBox from '@server/startup/VariableBox';
import { getServerStartup, updateStartupVariable } from '@/api/routes/server/startup';
import useFlash from '@/plugins/useFlash';
import { usePermissions } from '@/plugins/usePermissions';
import PageContentBlock from '@/elements/PageContentBlock';
import { Alert } from '@/elements/alert';
import {
    ArrowPathIcon,
    ArrowTopRightOnSquareIcon,
    CheckIcon,
    ClipboardDocumentIcon,
    GlobeAltIcon,
} from '@heroicons/react/24/outline';

const DOMAIN_PATTERN = /^[a-zA-Z0-9]([a-zA-Z0-9.-]*[a-zA-Z0-9])?$/;

interface DomainRecord {
    type: string;
    name: string;
    value: string;
    proxied: boolean;
}

interface DomainInfo {
    domain: string;
    port: number;
    expected_ip: string;
    txt_name: string;
    txt_value: string;
    records: DomainRecord[];
    website_url: string | null;
    check?: {
        a_records: string[];
        a_ok: boolean;
        txt_records: string[];
        txt_ok: boolean;
        checked_at: string;
    };
}

const CopyButton = ({ value, label }: { value: string; label?: string }) => {
    const [copied, setCopied] = useState(false);

    const copy = () => {
        navigator.clipboard?.writeText(value).then(() => {
            setCopied(true);
            setTimeout(() => setCopied(false), 1500);
        });
    };

    return (
        <button
            type={'button'}
            onClick={copy}
            title={label ? `Salin ${label}` : 'Salin'}
            className={
                'inline-flex shrink-0 items-center gap-1 rounded-md border border-white/10 bg-white/5 px-2 py-1 text-xs text-neutral-300 transition-colors hover:bg-white/10 hover:text-neutral-100'
            }
        >
            {copied ? <CheckIcon className={'h-3.5 w-3.5 text-green-400'} /> : <ClipboardDocumentIcon className={'h-3.5 w-3.5'} />}
            {copied ? 'Tersalin' : 'Salin'}
        </button>
    );
};

const DomainContainer = () => {
    const FLASH_KEY = 'server:domain';
    const { addFlash, clearFlashes, clearAndAddHttpError } = useFlash();
    const [canEdit] = usePermissions(['startup.update']);

    const server = ServerContext.useStoreState(state => state.server.data!);
    const uuid = server.uuid;
    const variables = ServerContext.useStoreState(
        ({ server }) => ({
            variables: server.data!.variables,
            invocation: server.data!.invocation,
            dockerImage: server.data!.dockerImage,
        }),
        (a, b) => JSON.stringify(a) === JSON.stringify(b),
    );

    const { data, error, isValidating, mutate } = getServerStartup(uuid, {
        ...variables,
        dockerImages: { [variables.dockerImage]: variables.dockerImage },
    });

    const setServerFromState = ServerContext.useStoreActions(actions => actions.server.setServerFromState);

    useEffect(() => {
        mutate();
    }, []);

    useEffect(() => {
        if (!data) return;

        setServerFromState(s => ({
            ...s,
            variables: data.variables,
            invocation: data.invocation,
        }));
    }, [data]);

    const domainVariable = data?.variables.find(variable => variable.envVariable === 'DOMAIN');
    const otherVariables = useMemo(
        () => (data?.variables || []).filter(variable => variable.envVariable !== 'DOMAIN'),
        [data],
    );

    const [domain, setDomain] = useState('');
    const [saving, setSaving] = useState(false);
    const [info, setInfo] = useState<DomainInfo | null>(null);
    const [checking, setChecking] = useState(false);

    useEffect(() => {
        if (!domainVariable) return;
        setDomain(domainVariable.serverValue || domainVariable.defaultValue || '');
    }, [domainVariable?.serverValue, domainVariable?.defaultValue]);

    const loadInfo = (check = false) => {
        if (check) setChecking(true);

        http.get(`/api/client/servers/${uuid}/domain${check ? '/check' : ''}`)
            .then(({ data }) => setInfo(data as DomainInfo))
            .catch(() => undefined)
            .then(() => setChecking(false));
    };

    useEffect(() => {
        loadInfo(false);
    }, [uuid, domain]);

    const normalizedDomain = domain.trim().toLowerCase();
    const isValidDomain =
        normalizedDomain.length > 0 && normalizedDomain.length <= 253 && DOMAIN_PATTERN.test(normalizedDomain);
    const savedDomain = (domainVariable?.serverValue || domainVariable?.defaultValue || '').trim().toLowerCase();
    const dirty = normalizedDomain !== savedDomain;
    const canSave = canEdit && !!domainVariable?.isEditable && isValidDomain && dirty && !saving;

    const submit = (event: FormEvent) => {
        event.preventDefault();
        if (!canSave) return;

        setSaving(true);
        clearFlashes(FLASH_KEY);

        updateStartupVariable(uuid, 'DOMAIN', normalizedDomain)
            .then(([response, invocation]) => {
                mutate(
                    d => ({
                        ...d!,
                        invocation,
                        variables: (d!.variables || []).map(v =>
                            v.envVariable === response.envVariable ? response : v,
                        ),
                    }),
                    false,
                );
                setServerFromState(s => ({ ...s, invocation }));
                addFlash({
                    key: FLASH_KEY,
                    type: 'success',
                    message: `Domain ${normalizedDomain} disimpan. Restart server agar konfigurasi Nginx memakai domain baru.`,
                });
                loadInfo(false);
            })
            .catch(error => {
                console.error(error);
                clearAndAddHttpError({ key: FLASH_KEY, error });
            })
            .then(() => setSaving(false));
    };

    if (!data) {
        return !error || (error && isValidating) ? (
            <Spinner centered size={Spinner.Size.LARGE} />
        ) : (
            <ServerError title={'Oops!'} message={httpErrorToHuman(error)} onRetry={() => mutate()} />
        );
    }

    const allocation = server.allocations.find(a => a.isDefault) || server.allocations[0];
    const port = info?.port ?? allocation?.port ?? 80;

    return (
        <PageContentBlock
            title={'Domain'}
            header
            description={'Atur domain website yang di-host di server Nginx ini. Domain tetap milik kamu — arahkan DNS dari Cloudflare atau provider DNS pilihanmu.'}
            showFlashKey={FLASH_KEY}
        >
            <div className={'grid gap-6 lg:grid-cols-2'}>
                <TitledGreyBox title={'Domain Website'} icon={GlobeAltIcon}>
                    <form onSubmit={submit}>
                        <label
                            className={'mb-2 block text-xs uppercase tracking-wide text-neutral-400'}
                            htmlFor={'domain'}
                        >
                            Domain utama (tanpa http:// dan tanpa garis miring)
                        </label>
                        <div className={'flex gap-2'}>
                            <Input
                                id={'domain'}
                                name={'DOMAIN'}
                                value={domain}
                                onChange={e => setDomain(e.currentTarget.value)}
                                placeholder={'example.com'}
                                disabled={!canEdit || !domainVariable?.isEditable}
                                autoComplete={'off'}
                                spellCheck={false}
                            />
                            <Button type={'submit'} loading={saving} disabled={!canSave}>
                                Simpan
                            </Button>
                        </div>
                        {domain.length > 0 && !isValidDomain && (
                            <p className={'mt-2 text-xs text-red-400'}>
                                Domain tidak valid. Gunakan format seperti <code>example.com</code> tanpa http:// atau /.
                            </p>
                        )}
                        {domainVariable?.description && (
                            <p className={'mt-2 text-xs text-neutral-300'}>{domainVariable.description}</p>
                        )}
                        {!domainVariable?.isEditable && (
                            <p className={'mt-2 text-xs text-neutral-300'}>Domain ini hanya bisa diubah oleh admin.</p>
                        )}
                        {info?.website_url && (
                            <div className={'mt-4'}>
                                <a
                                    href={info.website_url}
                                    target={'_blank'}
                                    rel={'noreferrer noopener'}
                                    className={'inline-flex items-center gap-1 text-sm text-blue-400 hover:text-blue-300'}
                                >
                                    Buka {normalizedDomain}
                                    <ArrowTopRightOnSquareIcon className={'h-4 w-4'} />
                                </a>
                            </div>
                        )}
                    </form>
                    <div className={'mt-5 space-y-2 border-t border-white/10 pt-4 text-xs text-neutral-400'}>
                        <p>
                            Server Nginx ini listen di port{' '}
                            <span className={'font-mono text-neutral-200'}>{port}</span>.
                            {port !== 80
                                ? ' Supaya domain bisa dibuka tanpa menuliskan port, gunakan alokasi port 80 atau reverse proxy.'
                                : ' Port 80 sudah aktif, domain bisa langsung diakses tanpa menuliskan port.'}
                        </p>
                        <p>
                            Setelah menyimpan domain atau menambah DNS, restart server dari halaman Console. File website ada di
                            folder <code>public/</code> (halaman utama <code>public/index.html</code>).
                        </p>
                        <Link
                            to={`/server/${server.id}`}
                            className={'inline-flex items-center gap-1 text-sm text-blue-400 hover:text-blue-300'}
                        >
                            Buka Console untuk restart
                        </Link>
                    </div>
                </TitledGreyBox>

                <TitledGreyBox title={'DNS & Cloudflare'}>
                    <div className={'space-y-4 text-sm text-neutral-300'}>
                        <Alert type={'info'}>
                            Domain bebas pakai punya sendiri. Tambahkan record di bawah ini di Cloudflare (menu DNS →
                            Records → Add record) atau di provider DNS lain.
                        </Alert>
                        {info ? (
                            <>
                                <div className={'overflow-x-auto rounded-lg border border-white/10'}>
                                    <table className={'w-full text-left text-xs'}>
                                        <thead className={'bg-white/5 text-neutral-400'}>
                                            <tr>
                                                <th className={'px-3 py-2'}>Tipe</th>
                                                <th className={'px-3 py-2'}>Nama</th>
                                                <th className={'px-3 py-2'}>Isi / Value</th>
                                                <th className={'px-3 py-2'}>Proxy</th>
                                                <th className={'px-3 py-2'} />
                                            </tr>
                                        </thead>
                                        <tbody>
                                            {info.records.map((record, index) => (
                                                <tr key={`${record.type}-${record.name}-${index}`} className={'border-t border-white/10'}>
                                                    <td className={'px-3 py-2 font-mono'}>{record.type}</td>
                                                    <td className={'px-3 py-2 font-mono break-all'}>{record.name}</td>
                                                    <td className={'px-3 py-2 font-mono break-all'}>{record.value}</td>
                                                    <td className={'px-3 py-2 text-neutral-400'}>DNS only</td>
                                                    <td className={'px-3 py-2 text-right'}>
                                                        <CopyButton value={record.value} label={`${record.type} ${record.name}`} />
                                                    </td>
                                                </tr>
                                            ))}
                                        </tbody>
                                    </table>
                                </div>
                                <div className={'rounded-lg border border-white/10 bg-white/5 p-3 text-xs text-neutral-400'}>
                                    <p className={'font-semibold text-neutral-200'}>TXT verifikasi kepemilikan</p>
                                    <p className={'mt-1'}>
                                        Nama: <code className={'break-all text-neutral-200'}>{info.txt_name}</code>
                                    </p>
                                    <p className={'mt-1 flex flex-wrap items-center gap-2'}>
                                        Isi: <code className={'break-all text-neutral-200'}>{info.txt_value}</code>
                                        <CopyButton value={info.txt_value} label={'TXT'} />
                                    </p>
                                    <p className={'mt-2'}>
                                        TXT ini membuktikan domain milikmu dan dipakai panel untuk verifikasi. Simpan record TXT
                                        selama domain terpasang.
                                    </p>
                                </div>
                                <Alert type={'warning'} small>
                                    <span>
                                        Di Cloudflare pilih <strong>DNS only</strong> (awan abu-abu) untuk record A. Proxy oranye
                                        hanya mendukung port 80/443, sedangkan server ini listen di port {port}.
                                    </span>
                                </Alert>
                                <div className={'flex flex-wrap items-center gap-3'}>
                                    <Button
                                        type={'button'}
                                        size={Button.Sizes.Small}
                                        variant={Button.Variants.Secondary}
                                        onClick={() => loadInfo(true)}
                                        loading={checking}
                                    >
                                        <ArrowPathIcon className={'h-4 w-4'} /> Cek DNS Sekarang
                                    </Button>
                                    {info.check && (
                                        <div className={'flex flex-wrap gap-2 text-xs'}>
                                            <span
                                                className={
                                                    info.check.a_ok
                                                        ? 'rounded-full bg-green-500/15 px-2 py-1 text-green-300'
                                                        : 'rounded-full bg-yellow-500/15 px-2 py-1 text-yellow-300'
                                                }
                                            >
                                                A record: {info.check.a_ok ? 'OK' : 'belum sesuai'}
                                            </span>
                                            <span
                                                className={
                                                    info.check.txt_ok
                                                        ? 'rounded-full bg-green-500/15 px-2 py-1 text-green-300'
                                                        : 'rounded-full bg-yellow-500/15 px-2 py-1 text-yellow-300'
                                                }
                                            >
                                                TXT: {info.check.txt_ok ? 'OK' : 'belum ditemukan'}
                                            </span>
                                        </div>
                                    )}
                                </div>
                                {info.check && info.check.a_records.length > 0 && (
                                    <p className={'text-xs text-neutral-500'}>
                                        A record terbaca: <span className={'font-mono'}>{info.check.a_records.join(', ')}</span>
                                    </p>
                                )}
                            </>
                        ) : (
                            <p className={'text-xs text-neutral-400'}>Memuat rekomendasi DNS…</p>
                        )}
                    </div>
                </TitledGreyBox>
            </div>

            {otherVariables.length > 0 && (
                <>
                    <h3 className={'mb-2 mt-8 text-2xl'}>Pengaturan Lain</h3>
                    <div className={'grid gap-8 md:grid-cols-2'}>
                        {otherVariables.map(variable => (
                            <VariableBox key={variable.envVariable} variable={variable} />
                        ))}
                    </div>
                </>
            )}
        </PageContentBlock>
    );
};

export default DomainContainer;
