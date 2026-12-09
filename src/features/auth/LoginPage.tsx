import { useEffect, useState, type FormEvent } from 'react';
import { Link, useLocation, useNavigate } from 'react-router-dom';
import { useAuth } from './AuthContext';
import { AuthMessage, AuthPageLayout, SubmitButton } from './AuthPageLayout';
import { PasswordField } from './PasswordField';
import { getFriendlyAuthError, isUnconfirmedEmailError, signIn } from '../../services/authService';

const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;
const PENDING_EMAIL_KEY = 'omc_pending_verification_email';

export default function LoginPage() {
  const location = useLocation();
  const navigate = useNavigate();
  const state = location.state as { from?: string; message?: string; email?: string } | null;
  const [email, setEmail] = useState(state?.email ?? '');
  const [password, setPassword] = useState('');
  const [stayLoggedIn, setStayLoggedIn] = useState(true);
  const [submitting, setSubmitting] = useState(false);
  const [error, setError] = useState('');
  const [needsVerification, setNeedsVerification] = useState(false);
  const [redirectAfterLogin, setRedirectAfterLogin] = useState(false);
  const { user } = useAuth();
  const destination = state?.from?.startsWith('/') && state.from !== '/login' ? state.from : '/app';

  useEffect(() => {
    if (user && redirectAfterLogin) navigate(destination, { replace: true });
  }, [user, redirectAfterLogin, destination, navigate]);

  function handleOpenVerification() {
    const trimmedEmail = email.trim();
    if (trimmedEmail) {
      try {
        sessionStorage.setItem(PENDING_EMAIL_KEY, trimmedEmail);
      } catch {
        // Ignore storage error
      }
    }
    navigate('/check-email', { state: { email: trimmedEmail } });
  }

  async function handleSubmit(event: FormEvent<HTMLFormElement>) {
    event.preventDefault();
    if (submitting) return;
    setError('');
    setNeedsVerification(false);
    const trimmedEmail = email.trim();
    if (!EMAIL_PATTERN.test(trimmedEmail)) {
      setError('Enter a valid email address.');
      return;
    }
    if (!password) {
      setError('Enter your password.');
      return;
    }
    setSubmitting(true);
    try {
      const result = await signIn(trimmedEmail, password, stayLoggedIn);
      if (!result.session) {
        try {
          sessionStorage.setItem(PENDING_EMAIL_KEY, trimmedEmail);
        } catch {
          // Ignore storage error
        }
        setNeedsVerification(true);
        setError('Please confirm your email with your 6-digit code before signing in.');
      } else {
        setRedirectAfterLogin(true);
      }
    } catch (authError) {
      if (isUnconfirmedEmailError(authError)) {
        try {
          sessionStorage.setItem(PENDING_EMAIL_KEY, trimmedEmail);
        } catch {
          // Ignore storage error
        }
        setNeedsVerification(true);
      }
      setError(getFriendlyAuthError(authError));
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <AuthPageLayout
      title="Welcome back"
      description="Sign in to manage your station’s daily close."
      footer={<>New to OMC Manager? <Link to="/signup" className="font-semibold text-amber-300 hover:text-amber-200">Create an account</Link></>}
    >
      <form onSubmit={handleSubmit} className="space-y-5" noValidate>
        {state?.message && <AuthMessage kind="success">{state.message}</AuthMessage>}
        {error && <AuthMessage>{error}</AuthMessage>}
        {needsVerification && (
          <button
            type="button"
            onClick={handleOpenVerification}
            className="min-h-11 w-full rounded-xl border border-amber-500/40 bg-amber-500/10 px-4 py-2.5 text-sm font-semibold text-amber-200 transition hover:bg-amber-500/20"
          >
            Verify email with 6-digit code
          </button>
        )}
        <div>
          <label htmlFor="login-email" className="mb-1.5 block text-sm font-semibold text-slate-200">Email address</label>
          <input
            id="login-email"
            name="email"
            type="email"
            value={email}
            onChange={(event) => setEmail(event.target.value)}
            autoComplete="email"
            inputMode="email"
            required
            className="min-h-12 w-full rounded-xl border border-slate-700 bg-slate-950 px-3.5 py-3 text-sm text-white outline-none transition focus:border-amber-400 focus:ring-2 focus:ring-amber-400/20"
          />
        </div>
        <PasswordField id="login-password" label="Password" value={password} onChange={setPassword} autoComplete="current-password" />
        <label className="flex min-h-11 items-center gap-3 text-sm text-slate-300">
          <input
            type="checkbox"
            checked={stayLoggedIn}
            onChange={(event) => setStayLoggedIn(event.target.checked)}
            className="h-4 w-4 rounded border-slate-600 bg-slate-950 text-amber-500 focus:ring-amber-400"
          />
          Stay logged in on this device
        </label>
        <div className="flex items-center justify-between gap-3 text-sm">
          <button
            type="button"
            onClick={handleOpenVerification}
            className="font-semibold text-slate-300 hover:text-white"
          >
            Enter 6-digit code
          </button>
          <Link to="/forgot-password" className="font-semibold text-amber-300 hover:text-amber-200">Forgot password?</Link>
        </div>
        <SubmitButton loading={submitting}>Sign in</SubmitButton>
      </form>
    </AuthPageLayout>
  );
}
