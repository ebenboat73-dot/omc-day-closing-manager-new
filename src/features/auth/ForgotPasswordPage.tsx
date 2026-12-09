import { useState, type FormEvent } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { getFriendlyAuthError, sendPasswordReset } from '../../services/authService';
import { AuthMessage, AuthPageLayout, SubmitButton } from './AuthPageLayout';

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const RECOVERY_EMAIL_KEY = 'omc_pending_recovery_email';
const RECOVERY_RESEND_UNTIL_KEY = 'omc_recovery_resend_until';
const RESEND_COOLDOWN_MS = 60_000;

export default function ForgotPasswordPage() {
  const [email, setEmail] = useState('');
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');
  const navigate = useNavigate();

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (submitting) return;
    setError('');
    const trimmedEmail = email.trim();
    if (!EMAIL_PATTERN.test(trimmedEmail)) {
      setError('Enter a valid email address.');
      return;
    }
    setSubmitting(true);
    try {
      await sendPasswordReset(trimmedEmail);
      try {
        sessionStorage.setItem(RECOVERY_EMAIL_KEY, trimmedEmail);
        sessionStorage.setItem(RECOVERY_RESEND_UNTIL_KEY, String(Date.now() + RESEND_COOLDOWN_MS));
      } catch {
        // Ignore storage error
      }
      navigate('/reset-password', {
        replace: true,
        state: { email: trimmedEmail, sent: true },
      });
    } catch (authError) {
      const message = getFriendlyAuthError(authError);
      if (/user not found|email not found/i.test(message)) {
        try {
          sessionStorage.setItem(RECOVERY_EMAIL_KEY, trimmedEmail);
        } catch {
          // Ignore storage error
        }
        navigate('/reset-password', {
          replace: true,
          state: { email: trimmedEmail, sent: true },
        });
      } else {
        setError(message);
      }
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <AuthPageLayout title="Reset your password" description="Enter the email address linked to your account to receive a 6-digit code.">
      <form onSubmit={handleSubmit} className="space-y-5" noValidate>
        {error && <AuthMessage>{error}</AuthMessage>}
        <div>
          <label htmlFor="forgot-email" className="mb-1.5 block text-sm font-semibold text-slate-200">Email address</label>
          <input
            id="forgot-email"
            name="email"
            type="email"
            value={email}
            onChange={(event) => setEmail(event.target.value)}
            autoComplete="email"
            inputMode="email"
            required
            className="min-h-12 w-full rounded-xl border border-slate-700 bg-slate-950 px-3.5 py-3 text-sm text-white outline-none focus:border-amber-400 focus:ring-2 focus:ring-amber-400/20"
          />
        </div>
        <SubmitButton loading={submitting}>Send 6-digit reset code</SubmitButton>
        <div className="flex items-center justify-between gap-3 text-sm">
          <Link to="/reset-password" state={{ email: email.trim() }} className="font-semibold text-slate-300 hover:text-white">
            Already have a code?
          </Link>
          <Link to="/login" className="font-semibold text-amber-300 hover:text-amber-200">Back to sign in</Link>
        </div>
      </form>
    </AuthPageLayout>
  );
}
