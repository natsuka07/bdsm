import { useState, type FormEvent } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { Alert } from '../../components/ui/Alert';
import { Field } from '../../components/ui/Field';
import { MoneyInput } from '../../components/ui/MoneyInput';
import { getErrorMessage, getFieldErrors } from '../../lib/errors';
import { formatRupiah, todayWIB } from '../../lib/format';
import { api } from '../../services/api';
import type {
  ApiResponse,
  CreatePengeluaranItem,
  CreatePengeluaranPayload,
  KategoriPengeluaran,
} from '../../types/api';

const KATEGORI: KategoriPengeluaran[] = ['Bahan Baku', 'Upah Jahit', 'Listrik', 'Lain-lain'];
const MAX_RUPIAH = 9_999_999_999;

interface PengeluaranDraft {
  kategori: KategoriPengeluaran | '';
  jumlah: number | null;
  keterangan: string;
}

type ItemErrors = Partial<Record<'kategori_pengeluaran' | 'jumlah' | 'keterangan', string>>;
type Errors = Partial<Record<'tanggal_pengeluaran', string>> & { items?: ItemErrors[] };

const emptyItem = (): PengeluaranDraft => ({ kategori: '', jumlah: null, keterangan: '' });

/** SCR-10: tambah pengeluaran (mendukung banyak item pengeluaran sekaligus). */
export function TambahPengeluaranPage() {
  const navigate = useNavigate();
  const [tanggal, setTanggal] = useState(todayWIB());
  const [items, setItems] = useState<PengeluaranDraft[]>([emptyItem()]);
  const [errors, setErrors] = useState<Errors>({});
  const [serverError, setServerError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  const total = items.reduce((sum, it) => sum + (it.jumlah && it.jumlah > 0 ? it.jumlah : 0), 0);

  const updateItem = (idx: number, patch: Partial<PengeluaranDraft>) => {
    setItems((prev) => prev.map((it, i) => (i === idx ? { ...it, ...patch } : it)));
  };

  const addItem = () => {
    setItems((prev) => [...prev, emptyItem()]);
  };

  const removeItem = (idx: number) => {
    setItems((prev) => (prev.length > 1 ? prev.filter((_, i) => i !== idx) : prev));
  };

  const validate = (): Errors => {
    const e: Errors = {};
    if (!tanggal) e.tanggal_pengeluaran = 'Tanggal pengeluaran wajib diisi';

    const itemErrs: ItemErrors[] = items.map((it) => {
      const ie: ItemErrors = {};
      if (!it.kategori) ie.kategori_pengeluaran = 'Pilih kategori biaya';
      if (!it.jumlah || it.jumlah <= 0) {
        ie.jumlah = 'Nominal pengeluaran wajib diisi dengan angka lebih dari 0';
      } else if (it.jumlah > MAX_RUPIAH) {
        ie.jumlah = 'Nominal melebihi batas yang diizinkan.';
      }
      if (it.kategori === 'Lain-lain' && !it.keterangan.trim()) {
        ie.keterangan = 'Keterangan wajib diisi untuk kategori Lain-lain';
      } else if (it.keterangan.trim().length > 255) {
        ie.keterangan = 'Keterangan maksimal 255 karakter';
      }
      return ie;
    });

    if (itemErrs.some((ie) => Object.keys(ie).length > 0)) {
      e.items = itemErrs;
    }
    return e;
  };

  const onSubmit = async (ev: FormEvent) => {
    ev.preventDefault();
    if (saving) return;
    setServerError(null);
    const found = validate();
    setErrors(found);
    if (Object.keys(found).length > 0) return;

    const parsedItems: CreatePengeluaranItem[] = items.map((it) => ({
      kategori_pengeluaran: it.kategori as KategoriPengeluaran,
      jumlah: it.jumlah ?? 0,
      ...(it.keterangan.trim() ? { keterangan: it.keterangan.trim() } : {}),
    }));

    const payload: CreatePengeluaranPayload = {
      tanggal_pengeluaran: tanggal,
      items: parsedItems,
    };

    setSaving(true);
    try {
      await api.post<ApiResponse<{ pengeluaran_id: string | null; count?: number }>>('/pengeluaran', payload);
      const flashMsg =
        parsedItems.length === 1
          ? `Pengeluaran ${parsedItems[0].kategori_pengeluaran} sebesar ${formatRupiah(total)} berhasil disimpan.`
          : `${parsedItems.length} pengeluaran berhasil disimpan (Total ${formatRupiah(total)}).`;
      navigate('/pengeluaran', { state: { flash: flashMsg } });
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
        <h2>Tambah Pengeluaran</h2>
        <Link to="/pengeluaran" className="btn btn-secondary">Kembali</Link>
      </div>

      {serverError && <Alert kind="error">{serverError}</Alert>}

      <form className="card form-card" onSubmit={onSubmit} noValidate>
        <Field label="Tanggal pengeluaran" error={errors.tanggal_pengeluaran}>
          {(id) => <input id={id} type="date" className="form-input" value={tanggal} onChange={(e) => setTanggal(e.target.value)} />}
        </Field>

        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.6rem' }}>
          <span className="form-label" style={{ marginBottom: 0 }}>Daftar Item Pengeluaran ({items.length})</span>
          <button type="button" className="btn btn-secondary btn-sm" onClick={addItem}>
            + Tambah item
          </button>
        </div>

        <div className="item-list">
          {items.map((it, idx) => {
            const ie = errors.items?.[idx] ?? {};
            return (
              <div className="item-box" key={idx}>
                <div className="item-box-header">
                  <span>Pengeluaran #{idx + 1}</span>
                  {items.length > 1 && (
                    <button type="button" className="btn btn-danger btn-sm" onClick={() => removeItem(idx)}>
                      Hapus
                    </button>
                  )}
                </div>

                <div className="form-row">
                  <Field label="Kategori biaya" error={ie.kategori_pengeluaran}>
                    {(id) => (
                      <select
                        id={id}
                        className="form-select"
                        value={it.kategori}
                        onChange={(e) => updateItem(idx, { kategori: e.target.value as KategoriPengeluaran | '' })}
                      >
                        <option value="">Pilih kategori</option>
                        {KATEGORI.map((k) => <option key={k} value={k}>{k}</option>)}
                      </select>
                    )}
                  </Field>
                  <Field label="Nominal" error={ie.jumlah}>
                    {(id) => (
                      <MoneyInput
                        id={id}
                        value={it.jumlah}
                        onChange={(val) => updateItem(idx, { jumlah: val })}
                        invalid={Boolean(ie.jumlah)}
                      />
                    )}
                  </Field>
                </div>

                <Field label={it.kategori === 'Lain-lain' ? 'Keterangan' : 'Keterangan (opsional)'} error={ie.keterangan}>
                  {(id) => (
                    <textarea
                      id={id}
                      className="form-textarea"
                      rows={2}
                      maxLength={255}
                      value={it.keterangan}
                      onChange={(e) => updateItem(idx, { keterangan: e.target.value })}
                    />
                  )}
                </Field>
              </div>
            );
          })}
        </div>

        <dl className="summary-box" aria-live="polite">
          <div><dt>Total pengeluaran</dt><dd>{formatRupiah(total)}</dd></div>
        </dl>

        <div className="toolbar">
          <button type="submit" className="btn btn-primary" disabled={saving}>{saving ? 'Menyimpan...' : 'Simpan pengeluaran'}</button>
          <Link to="/pengeluaran" className="btn btn-secondary">Batal</Link>
        </div>
      </form>
    </div>
  );
}
