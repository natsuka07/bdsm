import { useEffect, useState, type FormEvent } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { Alert } from '../../components/ui/Alert';
import { Field } from '../../components/ui/Field';
import { MoneyInput } from '../../components/ui/MoneyInput';
import { useApiGet } from '../../hooks/useApiGet';
import { getErrorMessage, getFieldErrors } from '../../lib/errors';
import { formatRupiah } from '../../lib/format';
import { api } from '../../services/api';
import type { ApiResponse, KategoriPengeluaran, PengeluaranRow } from '../../types/api';

const KATEGORI: KategoriPengeluaran[] = ['Bahan Baku', 'Upah Jahit', 'Listrik', 'Lain-lain'];
const MAX_RUPIAH = 9_999_999_999;

type Errors = Partial<Record<'tanggal_pengeluaran' | 'kategori_pengeluaran' | 'jumlah' | 'keterangan', string>>;

export function EditPengeluaranPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { data: detail, loading, error: loadError, reload } = useApiGet<PengeluaranRow>(`/pengeluaran/${id}`);

  const [tanggal, setTanggal] = useState('');
  const [kategori, setKategori] = useState<KategoriPengeluaran | ''>('');
  const [jumlah, setJumlah] = useState<number | null>(null);
  const [keterangan, setKeterangan] = useState('');
  const [errors, setErrors] = useState<Errors>({});
  const [serverError, setServerError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!detail) return;
    setTanggal(detail.tanggal_pengeluaran);
    setKategori(detail.kategori_pengeluaran);
    setJumlah(detail.jumlah);
    setKeterangan(detail.keterangan ?? '');
  }, [detail]);

  if (loading) return <div>Memuat data pengeluaran...</div>;
  if (loadError || !detail) {
    return (
      <div>
        <Alert kind="error" onRetry={reload}>{loadError ?? 'Data pengeluaran tidak ditemukan.'}</Alert>
        <Link to="/pengeluaran" className="btn btn-secondary">Kembali ke daftar pengeluaran</Link>
      </div>
    );
  }

  const validate = (): Errors => {
    const e: Errors = {};
    if (!tanggal) e.tanggal_pengeluaran = 'Tanggal pengeluaran wajib diisi';
    if (!kategori) e.kategori_pengeluaran = 'Pilih kategori biaya';
    if (!jumlah || jumlah <= 0) {
      e.jumlah = 'Nominal pengeluaran wajib diisi dengan angka lebih dari 0';
    } else if (jumlah > MAX_RUPIAH) {
      e.jumlah = 'Nominal melebihi batas yang diizinkan.';
    }
    if (kategori === 'Lain-lain' && !keterangan.trim()) {
      e.keterangan = 'Keterangan wajib diisi untuk kategori Lain-lain';
    } else if (keterangan.trim().length > 255) {
      e.keterangan = 'Keterangan maksimal 255 karakter';
    }
    return e;
  };

  const onSubmit = async (ev: FormEvent) => {
    ev.preventDefault();
    if (saving || !id) return;
    setServerError(null);
    const found = validate();
    setErrors(found);
    if (Object.keys(found).length > 0) return;

    const payload = {
      tanggal_pengeluaran: tanggal,
      kategori_pengeluaran: kategori as KategoriPengeluaran,
      jumlah: jumlah ?? 0,
      ...(keterangan.trim() ? { keterangan: keterangan.trim() } : {}),
    };

    setSaving(true);
    try {
      await api.put<ApiResponse<PengeluaranRow>>(`/pengeluaran/${id}`, payload);
      navigate('/pengeluaran', {
        state: { flash: `Pengeluaran ${payload.kategori_pengeluaran} sebesar ${formatRupiah(payload.jumlah)} berhasil diperbarui.` },
      });
    } catch (err) {
      setErrors(getFieldErrors(err));
      setServerError(getErrorMessage(err));
    } finally {
      setSaving(false);
    }
  };

  return (
    <div>
      <div className="page-header">
        <h2>Edit Pengeluaran</h2>
        <Link to="/pengeluaran" className="btn btn-secondary">Kembali</Link>
      </div>

      {serverError && <Alert kind="error">{serverError}</Alert>}

      <form className="card form-card" onSubmit={onSubmit} noValidate>
        <Field label="Tanggal pengeluaran" error={errors.tanggal_pengeluaran}>
          {(inputId) => (
            <input id={inputId} type="date" className="form-input" value={tanggal} onChange={(e) => setTanggal(e.target.value)} />
          )}
        </Field>

        <div className="form-row">
          <Field label="Kategori biaya" error={errors.kategori_pengeluaran}>
            {(inputId) => (
              <select
                id={inputId}
                className="form-select"
                value={kategori}
                onChange={(e) => setKategori(e.target.value as KategoriPengeluaran)}
              >
                <option value="">-- Pilih kategori --</option>
                {KATEGORI.map((k) => (
                  <option key={k} value={k}>{k}</option>
                ))}
              </select>
            )}
          </Field>

          <Field label="Nominal pengeluaran" error={errors.jumlah}>
            {(inputId) => <MoneyInput id={inputId} value={jumlah} onChange={setJumlah} />}
          </Field>
        </div>

        <Field
          label={kategori === 'Lain-lain' ? 'Keterangan (wajib untuk Lain-lain)' : 'Keterangan (opsional)'}
          error={errors.keterangan}
        >
          {(inputId) => (
            <textarea
              id={inputId}
              className="form-textarea"
              rows={3}
              maxLength={255}
              value={keterangan}
              onChange={(e) => setKeterangan(e.target.value)}
            />
          )}
        </Field>

        <div className="toolbar">
          <button type="submit" className="btn btn-primary" disabled={saving}>
            {saving ? 'Menyimpan...' : 'Simpan perubahan'}
          </button>
          <Link to="/pengeluaran" className="btn btn-secondary">Batal</Link>
        </div>
      </form>
    </div>
  );
}
