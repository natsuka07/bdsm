import { useState, type FormEvent } from 'react';
import { Link, Navigate, useNavigate } from 'react-router-dom';
import { Alert } from '../../components/ui/Alert';
import { Field } from '../../components/ui/Field';
import { useAuth } from '../../context/AuthContext';
import { getErrorMessage } from '../../lib/errors';
import { api } from '../../services/api';
import type { ApiResponse } from '../../types/api';

interface ForgotPasswordResult {
  username: string;
  masked_email: string;
  expires_in_minutes: number;
}

export function ForgotPasswordPage() {
  const { isAuthenticated } = useAuth();
  const navigate = useNavigate();

  const [step, setStep] = useState<'request' | 'reset'>('request');
  const [email, setEmail] = useState('');
  const [username, setUsername] = useState('');
  const [code, setCode] = useState('');
  const [newPassword, setNewPassword] = useState('');
  const [confirmPassword, setConfirmPassword] = useState('');

  const [info, setInfo] = useState<string | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [loading, setLoading] = useState(false);

  if (isAuthenticated) return <Navigate to="/dashboard" replace />;

  const handleRequestCode = async (e: FormEvent) => {
    e.preventDefault();
    if (loading) return;
    setError(null);
    setInfo(null);

    if (!email.trim()) {
      setError('Email pemilik wajib diisi.');
      return;
    }

    setLoading(true);
    try {
      const res = await api.post<ApiResponse<ForgotPasswordResult>>('/auth/forgot-password', {
        email: email.trim(),
        username: username.trim() || undefined,
      });
      const data = res.data.data;
      setUsername(data.username);
      setInfo(
        `Kode reset password untuk akun "${data.username}" telah dikirim ke email pemilik (${data.masked_email}). Berlaku ${data.expires_in_minutes} menit.`,
      );
      setStep('reset');
    } catch (err) {
      setError(getErrorMessage(err, 'Gagal mengirim kode reset password.'));
    } finally {
      setLoading(false);
    }
  };

  const handleResetPassword = async (e: FormEvent) => {
    e.preventDefault();
    if (loading) return;
    setError(null);

    if (!username.trim()) {
      setError('Username wajib diisi.');
      return;
    }
    if (!/^\d{6}$/.test(code.trim())) {
      setError('Kode reset harus berupa 6 digit angka.');
      return;
    }
    if (newPassword.length < 8) {
      setError('Password baru minimal 8 karakter.');
      return;
    }
    if (newPassword !== confirmPassword) {
      setError('Konfirmasi password tidak cocok.');
      return;
    }

    setLoading(true);
    try {
      await api.post<ApiResponse<null>>('/auth/reset-password', {
        username: username.trim(),
        code: code.trim(),
        new_password: newPassword,
      });
      navigate('/login', {
        replace: true,
        state: { flash: 'Password berhasil direset. Silakan masuk dengan password baru Anda.' },
      });
    } catch (err) {
      setError(getErrorMessage(err, 'Gagal mereset password.'));
    } finally {
      setLoading(false);
    }
  };

  return (
    <div className="login-page">
      <div className="card login-card">
        <h1 className="login-title">Reset Password</h1>
        <p className="login-subtitle">
          {step === 'request'
            ? 'Kode verifikasi hanya dikirim ke email pemilik yang terdaftar'
            : 'Masukkan kode 6 digit dari email pemilik dan password baru'}
        </p>

        {error && <Alert kind="error">{error}</Alert>}
        {info && <Alert kind="success">{info}</Alert>}

        {step === 'request' ? (
          <form onSubmit={handleRequestCode} noValidate>
            <Field label="Email Pemilik">
              {(id) => (
                <input
                  id={id}
                  type="email"
                  className="form-input"
                  autoComplete="email"
                  autoFocus
                  placeholder="pemilik@domain.com"
                  value={email}
                  onChange={(e) => setEmail(e.target.value)}
                  required
                />
              )}
            </Field>
            <Field label="Username Akun (opsional)" hint="Kosongkan untuk mereset password akun Pemilik utama.">
              {(id) => (
                <input
                  id={id}
                  type="text"
                  className="form-input"
                  autoComplete="username"
                  placeholder="Contoh: admin"
                  value={username}
                  onChange={(e) => setUsername(e.target.value)}
                />
              )}
            </Field>
            <button type="submit" className="btn btn-primary btn-block" disabled={loading || !email.trim()}>
              {loading ? 'Mengirim kode...' : 'Kirim Kode Reset'}
            </button>
            <div style={{ marginTop: '1rem', display: 'flex', justifyContent: 'space-between', fontSize: '0.875rem' }}>
              <Link to="/login">Kembali ke login</Link>
              <button
                type="button"
                className="btn-link"
                style={{ background: 'none', border: 'none', color: 'var(--primary)', cursor: 'pointer', padding: 0, font: 'inherit', textDecoration: 'underline' }}
                onClick={() => { setError(null); setInfo(null); setStep('reset'); }}
              >
                Sudah punya kode?
              </button>
            </div>
          </form>
        ) : (
          <form onSubmit={handleResetPassword} noValidate>
            <Field label="Username">
              {(id) => (
                <input
                  id={id}
                  type="text"
                  className="form-input"
                  autoComplete="username"
                  value={username}
                  onChange={(e) => setUsername(e.target.value)}
                  required
                />
              )}
            </Field>
            <Field label="Kode Reset (6 digit)">
              {(id) => (
                <input
                  id={id}
                  type="text"
                  inputMode="numeric"
                  maxLength={6}
                  className="form-input"
                  placeholder="123456"
                  value={code}
                  onChange={(e) => setCode(e.target.value.replace(/\D/g, '').slice(0, 6))}
                  required
                />
              )}
            </Field>
            <Field label="Password Baru" hint="Minimal 8 karakter.">
              {(id) => (
                <input
                  id={id}
                  type="password"
                  className="form-input"
                  autoComplete="new-password"
                  value={newPassword}
                  onChange={(e) => setNewPassword(e.target.value)}
                  required
                />
              )}
            </Field>
            <Field label="Konfirmasi Password Baru">
              {(id) => (
                <input
                  id={id}
                  type="password"
                  className="form-input"
                  autoComplete="new-password"
                  value={confirmPassword}
                  onChange={(e) => setConfirmPassword(e.target.value)}
                  required
                />
              )}
            </Field>
            <button
              type="submit"
              className="btn btn-primary btn-block"
              disabled={loading || !username.trim() || code.length !== 6 || !newPassword || !confirmPassword}
            >
              {loading ? 'Menyimpan...' : 'Simpan Password Baru'}
            </button>
            <div style={{ marginTop: '1rem', display: 'flex', justifyContent: 'space-between', fontSize: '0.875rem' }}>
              <button
                type="button"
                style={{ background: 'none', border: 'none', color: 'var(--primary)', cursor: 'pointer', padding: 0, font: 'inherit', textDecoration: 'underline' }}
                onClick={() => { setError(null); setInfo(null); setStep('request'); }}
              >
                Kirim ulang kode
              </button>
              <Link to="/login">Kembali ke login</Link>
            </div>
          </form>
        )}
      </div>
    </div>
  );
}
