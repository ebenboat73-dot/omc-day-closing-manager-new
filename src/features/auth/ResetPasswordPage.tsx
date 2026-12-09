import { useEffect, useState, type FormEvent } from 'react';
import { Link, useLocation } from 'react-router-dom';
import {
  getFriendlyAuthError,
  sendPasswordReset,
  updatePassword,
  verifyRecoveryCode,
} from '../../services/authService';
import { AuthMessage, AuthPageLayout, SubmitButton } from './AuthPageLayout';
import { PasswordField } from './PasswordField';
import { useAuth } from './AuthContext';

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const PASSWORD_PATTERN = /^(?=.*[A-Za-z])(?=.*\d).{8,}$/;
const RECOVERY_EMAIL_KEY = 'omc_pending_recovery_email';
const RECOVERY_RESEND_UNTIL_KEY = 'omc_recovery_resend_until';
const RESEND_COOLDOWN_MS = 60_000;

function readInitialCooldownSeconds(): number {
  try {
    const raw = sessionStorage.getItem(RECOVERY_RESEND_UNTIL_KEY);
    if (!raw) return 0;
    const remainingMs = Number(raw) - Date.now();
    return remainingMs > 0 ? Math.ceil(remainingMs / 1000) : 0;
  } catch {
    return 0;
  }
}

export default function ResetPasswordPage() {
  const location = useLocation();
  const state = location.state as { email?: string; sent?: boolean } | null;
  const initialEmail = (() => {
    if (state?.email) return state.email;
    try {
      return sessionStorage.getItem(RECOVERY_EMAIL_KEY) ?? '';
    } catch {
      return '';
    }
  })();

  const [email, setEmail] = useState(initialEmail);
  const [code, setCode] = useState('');
  const [password, setPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [resending, setResending] = useState(false);
  const [resendCooldown, setResendCooldown] = useState(readInitialCooldownSeconds);
  const [feedback, setFeedback] = useState(
    state?.sent ? 'If an account exists for that email, a 6-digit reset code has been sent.' : ''
  );
  const [error, setError] = useState('');
  const [updated, setUpdated] = useState(false);
  const { user, isPasswordRecovery, clearPasswordRecovery } = useAuth();

  useEffect(() => {
    if (resendCooldown <= 0) return;
    const timer = window.setInterval(() => {
      setResendCooldown((prev) => (prev <= 1 ? 0 : prev - 1));
    }, 1000);
    return () => window.clearInterval(timer);
  }, [resendCooldown]);

  function handleEmailChange(nextEmail: string) {
    setEmail(nextEmail);
    try {
      const trimmed = nextEmail.trim();
      if (trimmed) sessionStorage.setItem(RECOVERY_EMAIL_KEY, trimmed);
      else sessionStorage.removeItem(RECOVERY_EMAIL_KEY);
    } catch {
      // Ignore storage error
    }
  }

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (submitting) return;
    setError('');
    setFeedback('');

    const trimmedEmail = email.trim();
    const cleanedCode = code.replace(/\D/g, '').slice(0, 6);

    if (!isPasswordRecovery) {
      if (!EMAIL_PATTERN.test(trimmedEmail)) {
        setError('Enter the email address linked to your account.');
        return;
      }
      if (cleanedCode.length !== 6) {
        setError('Enter the 6-digit reset code from your email.');
        return;
      }
    }

    if (!PASSWORD_PATTERN.test(password)) {
      setError('Password must be at least 8 characters and include a letter and a number.');
      return;
    }
    if (password !== confirmPassword) {
      setError('The passwords do not match.');
      return;
    }

    setSubmitting(true);
    try {
      if (!isPasswordRecovery) {
        await verifyRecoveryCode(trimmedEmail, cleanedCode);
      }
      await updatePassword(password);
      try {
        sessionStorage.removeItem(RECOVERY_EMAIL_KEY);
        sessionStorage.removeItem(RECOVERY_RESEND_UNTIL_KEY);
      } catch {
        // Ignore storage error
      }
      clearPasswordRecovery();
      setUpdated(true);
    } catch (authError) {
      setError(getFriendlyAuthError(authError));
    } finally {
      setSubmitting(false);
    }
  }

  async function handleResend() {
    if (resending || resendCooldown > 0) return;
    setError('');
    setFeedback('');
    const trimmedEmail = email.trim();
    if (!EMAIL_PATTERN.test(trimmedEmail)) {
      setError('Enter a valid email address first.');
      return;
    }
    setResending(true);
    try {
      sessionStorage.setItem(RECOVERY_EMAIL_KEY, trimmedEmail);
    } catch {
      // Ignore storage error
    }
    try {
      await sendPasswordReset(trimmedEmail);
      try {
        sessionStorage.setItem(RECOVERY_RESEND_UNTIL_KEY, String(Date.now() + RESEND_COOLDOWN_MS));
      } catch {
        // Ignore storage error
      }
      setResendCooldown(Math.ceil(RESEND_COOLDOWN_MS / 1000));
      setFeedback('A new 6-digit reset code has been sent to your email.');
    } catch (authError) {
      setError(getFriendlyAuthError(authError));
    } finally {
      setResending(false);
    }
  }

  return (
    <AuthPageLayout
      title="Choose a new password"
      description={
        isPasswordRecovery
          ? 'Create a new password for your OMC Manager account.'
          : 'Enter the 6-digit code from your email and choose a new password.'
      }
    >
      {updated ? (
        <div className="space-y-4">
          <AuthMessage kind="success">Your password has been updated.</AuthMessage>
          <Link
            to={user ? '/app' : '/login'}
            className="flex min-h-12 items-center justify-center rounded-xl bg-amber-500 px-4 py-3 text-sm font-bold text-slate-950 hover:bg-amber-400"
          >
            {user ? 'Continue to dashboard' : 'Sign in with new password'}
          </Link>
        </div>
      ) : (
        <form onSubmit={handleSubmit} className="space-y-4" noValidate>
          {feedback && <AuthMessage kind="success">{feedback}</AuthMessage>}
          {error && <AuthMessage>{error}</AuthMessage>}
          {!isPasswordRecovery && (
            <>
              <div>
                <label htmlFor="reset-email" className="mb-1.5 block text-sm font-semibold text-slate-200">Email address</label>
                <input
                  id="reset-email"
                  name="email"
                  type="email"
                  value={email}
                  onChange={(event) => handleEmailChange(event.target.value)}
                  autoComplete="email"
                  inputMode="email"
                  required
                  className="min-h-12 w-full rounded-xl border border-slate-700 bg-slate-950 px-3.5 py-3 text-sm text-white outline-none focus:border-amber-400 focus:ring-2 focus:ring-amber-400/20"
                />
              </div>
              <div>
                <label htmlFor="reset-code" className="mb-1.5 block text-sm font-semibold text-slate-200">6-digit code</label>
                <input
                  id="reset-code"
                  name="code"
                  type="text"
                  value={code}
                  onChange={(event) => setCode(event.target.value.replace(/\D/g, '').slice(0, 6))}
                  inputMode="numeric"
                  autoComplete="one-time-code"
                  pattern="\d{6}"
                  maxLength={6}
                  placeholder="000000"
                  required
                  className="min-h-12 w-full rounded-xl border border-slate-700 bg-slate-950 px-3.5 py-3 text-center font-mono text-xl font-bold tracking-[0.4em] text-white outline-none focus:border-amber-400 focus:ring-2 focus:ring-amber-400/20"
                />
              </div>
            </>
          )}
          <PasswordField id="reset-password" label="New password" value={password} onChange={setPassword} autoComplete="new-password" />
          <PasswordField id="reset-confirm-password" label="Confirm new password" value={confirmPassword} onChange={setConfirmPassword} autoComplete="new-password" />
          <SubmitButton loading={submitting}>Update password</SubmitButton>
          {!isPasswordRecovery && (
            <button
              type="button"
              onClick={handleResend}
              disabled={resending || resendCooldown > 0}
              className="min-h-11 w-full rounded-xl border border-slate-700 bg-slate-950 px-4 py-2.5 text-sm font-semibold text-slate-200 transition hover:bg-slate-800 disabled:opacity-60"
            >
              {resending
                ? 'Sending code…'
                : resendCooldown > 0
                  ? `Resend 6-digit code in ${resendCooldown}s`
                  : 'Resend 6-digit code'}
            </button>
          )}
          <p className="text-center text-sm"><Link to="/login" className="font-semibold text-amber-300 hover:text-amber-200">Back to sign in</Link></p>
        </form>
      )}
    </AuthPageLayout>
  );
}
