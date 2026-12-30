import tw from 'twin.macro';
import { useState } from 'react';
import { WalletIcon } from '@heroicons/react/24/outline';
import AdminBox from '@/elements/AdminBox';
import Input from '@/elements/Input';
import { Button } from '@/elements/button';
import useFlash from '@/plugins/useFlash';
import { Context } from '@admin/management/users/UserRouter';
import { adjustUserRcoin } from '@/api/routes/admin/users';
import { useMoney } from '@admin/modules/billing/shared';

/**
 * Manual Rcoin adjustment for a user. Used as a fallback when the QRIS gateway
 * is down, or to correct a balance by hand.
 */
export default () => {
    const user = Context.useStoreState(state => state.user!);
    const setUser = Context.useStoreActions(actions => actions.setUser);
    const { addFlash, clearAndAddHttpError } = useFlash();
    const money = useMoney();

    const [amount, setAmount] = useState<string>('1000');
    const [description, setDescription] = useState<string>('');
    const [loading, setLoading] = useState<'add' | 'subtract' | null>(null);

    const submit = (action: 'add' | 'subtract') => {
        const value = Number(amount);

        if (!value || value <= 0) return;

        setLoading(action);

        adjustUserRcoin(user.id, value, action, description || undefined)
            .then(({ balance }) => {
                setUser({ ...user, rcoinBalance: balance });
                setDescription('');
                addFlash({
                    key: 'user:manage',
                    type: 'success',
                    message: action === 'add' ? 'Rcoin was added to the wallet.' : 'Rcoin was removed from the wallet.',
                });
            })
            .catch(error => clearAndAddHttpError({ key: 'user:manage', error }))
            .finally(() => setLoading(null));
    };

    return (
        <AdminBox icon={WalletIcon} title={'Rcoin wallet'} css={tw`relative w-full`}>
            <p css={tw`mb-3 text-sm text-neutral-400`}>
                Current balance: <span css={tw`font-semibold text-neutral-100`}>{money(user.rcoinBalance ?? 0)}</span>
            </p>
            <div css={tw`flex flex-col gap-2`}>
                <Input
                    type={'number'}
                    min={1}
                    step={500}
                    value={amount}
                    onChange={e => setAmount(e.currentTarget.value)}
                    placeholder={'1000'}
                />
                <Input
                    value={description}
                    onChange={e => setDescription(e.currentTarget.value)}
                    placeholder={'Note (optional)'}
                />
                <div css={tw`flex gap-2`}>
                    <Button
                        size={Button.Sizes.Small}
                        css={tw`flex-1`}
                        disabled={loading !== null}
                        onClick={() => submit('add')}
                    >
                        {loading === 'add' ? 'Adding…' : 'Add Rcoin'}
                    </Button>
                    <Button.Danger
                        size={Button.Sizes.Small}
                        css={tw`flex-1`}
                        disabled={loading !== null}
                        onClick={() => submit('subtract')}
                    >
                        {loading === 'subtract' ? 'Removing…' : 'Remove Rcoin'}
                    </Button.Danger>
                </div>
            </div>
            <p css={tw`mt-2 text-xs text-neutral-500`}>
                Used when the payment gateway is down, or to correct a balance by hand.
            </p>
        </AdminBox>
    );
};
