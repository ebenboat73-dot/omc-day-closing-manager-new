import { useEffect, useState, type FormEvent } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { getFriendlyAuthError, resendConfirmation, verifySignUpCode } from '../../services/authService';
import { ensureWorkspaceInitialized } from '../../services/repository';
import { AuthMessage, AuthPageLayout, SubmitButton } from './AuthPageLayout';

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const PENDING_EMAIL_KEY = 'omc_pending_verification_email';
const OTP_RESEND_UNTIL_KEY = 'omc_otp_resend_until';
const RESEND_COOLDOWN_MS = 60_000;

function readInitialCooldownSeconds(): number {
  try {
    const raw = sessionStorage.getItem(OTP_RESEND_UNTIL_KEY);
    if (!raw) return 0;
    const remainingMs = Number(raw) - Date.now();
    return remainingMs > 0 ? Math.ceil(remainingMs / 1000) : 0;
  } catch {
    return 0;
  }
}

export default function CheckEmailPage() {
  const location = useLocation();
  const navigate = useNavigate();
  const state = location.state as { email?: string; justSignedUp?: boolean } | null;
  const initialEmail = (() => {
    if (state?.email) return state.email;
    try {
      return sessionStorage.getItem(PENDING_EMAIL_KEY) ?? '';
    } catch {
      return '';
    }
  })();

  const [email, setEmail] = useState(initialEmail);
  const [code, setCode] = useState('');
  const [verifying, setVerifying] = useState(false);
  const [resending, setResending] = useState(false);
  const [resendCooldown, setResendCooldown] = useState(readInitialCooldownSeconds);
  const [feedback, setFeedback] = useState(
    state?.justSignedUp && initialEmail
      ? `A 6-digit verification code has been sent to ${initialEmail}.`
      : ''
  );
  const [error, setError] = useState('');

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
      if (trimmed) sessionStorage.setItem(PENDING_EMAIL_KEY, trimmed);
      else sessionStorage.removeItem(PENDING_EMAIL_KEY);
    } catch {
      // Ignore storage error
    }
  }

  async function handleVerify(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (verifying) return;
    setError('');
    setFeedback('');

    const trimmedEmail = email.trim();
    const cleanedCode = code.replace(/\D/g, '').slice(0, 6);

    if (!EMAIL_PATTERN.test(trimmedEmail)) {
      setError('Enter the email address you used to sign up.');
      return;
    }
    if (cleanedCode.length !== 6) {
      setError('Enter the 6-digit verification code from your email.');
      return;
    }

    setVerifying(true);
    try {
      const result = await verifySignUpCode(trimmedEmail, cleanedCode);
      if (result.session && result.user) {
        try {
          await ensureWorkspaceInitialized(result.user.id, {
            stationName: result.user.stationName,
            managerName: result.user.fullName,
          });
        } catch (workspaceError) {
          const msg = workspaceError instanceof Error ? workspaceError.message : '';
          if (!/schema cache|does not exist|could not find the table/i.test(msg)) {
            throw workspaceError;
          }
        }
        try {
          sessionStorage.removeItem(PENDING_EMAIL_KEY);
          sessionStorage.removeItem(OTP_RESEND_UNTIL_KEY);
        } catch {
          // Ignore storage error
        }
        navigate('/app', { replace: true });
      } else {
        try {
          sessionStorage.removeItem(PENDING_EMAIL_KEY);
          sessionStorage.removeItem(OTP_RESEND_UNTIL_KEY);
        } catch {
          // Ignore storage error
        }
        navigate('/login', {
          replace: true,
          state: { message: 'Email verified! Sign in with your password.' },
        });
      }
    } catch (authError) {
      setError(getFriendlyAuthError(authError));
    } finally {
      setVerifying(false);
    }
  }

  async function handleResend() {
    if (resending || resendCooldown > 0) return;
    setError('');
    setFeedback('');
    const trimmedEmail = email.trim();
    if (!EMAIL_PATTERN.test(trimmedEmail)) {
      setError('Enter a valid email address before requesting a new code.');
      return;
    }

    setResending(true);
    try {
      sessionStorage.setItem(PENDING_EMAIL_KEY, trimmedEmail);
    } catch {
      // Ignore storage error
    }
    try {
      await resendConfirmation(trimmedEmail);
      try {
        sessionStorage.setItem(OTP_RESEND_UNTIL_KEY, String(Date.now() + RESEND_COOLDOWN_MS));
      } catch {
        // Ignore storage error
      }
      setResendCooldown(Math.ceil(RESEND_COOLDOWN_MS / 1000));
      setFeedback('A new 6-digit verification code has been sent to your email.');
    } catch (authError) {
      setError(getFriendlyAuthError(authError));
    } finally {
      setResending(false);
    }
  }

  return (
    <AuthPageLayout
      title="Enter verification code"
      description="Enter the 6-digit code sent to your email to finish creating your account."
      footer={<>Already verified? <Link to="/login" className="font-semibold text-amber-300 hover:text-amber-200">Sign in</Link></>}
    >
      <form onSubmit={handleVerify} className="space-y-5" noValidate>
        {feedback && <AuthMessage kind="success">{feedback}</AuthMessage>}
        {error && <AuthMessage>{error}</AuthMessage>}

        <div>
          <label htmlFor="verify-email" className="mb-1.5 block text-sm font-semibold text-slate-200">
            Email address
          </label>
          <input
            id="verify-email"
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
          <label htmlFor="verify-code" className="mb-1.5 block text-sm font-semibold text-slate-200">
            6-digit code
          </label>
          <input
            id="verify-code"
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

        <SubmitButton loading={verifying}>Verify & sign in</SubmitButton>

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

        <p className="text-center text-xs text-slate-400">
          Need to use another email? <Link to="/signup" className="font-semibold text-amber-300 hover:text-amber-200">Create account again</Link>
        </p>
      </form>
    </AuthPageLayout>
  );
}
