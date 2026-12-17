import { useState, type FormEvent } from 'react';
import { Link, useNavigate } from 'react-router-dom';
import { Alert } from '../../components/ui/Alert';
import { Field } from '../../components/ui/Field';
import { MoneyInput } from '../../components/ui/MoneyInput';
import { getErrorMessage, getFieldErrors } from '../../lib/errors';
import { formatRupiah, todayWIB } from '../../lib/format';
import { api } from '../../services/api';
import type { ApiResponse, CreatePesananPayload, CreatePesananResult } from '../../types/api';

const MAX_RUPIAH = 9_999_999_999;

interface ItemDraft {
  rincian: string;
  kuantitas: string;
  harga: number | null;
}

type ItemErrors = Partial<Record<'rincian_pesanan' | 'kuantitas' | 'harga_per_item', string>>;
type Errors = Partial<Record<'nama_customer' | 'no_kontak' | 'dp' | 'tenggat', string>> & {
  items?: ItemErrors[];
};

const emptyItem = (): ItemDraft => ({ rincian: '', kuantitas: '', harga: null });

/** SCR-04: Tambah Pesanan (mendukung multi-item dalam satu pesanan). */
export function TambahPesananPage() {
  const navigate = useNavigate();
  const today = todayWIB();
  const [nama, setNama] = useState('');
  const [kontak, setKontak] = useState('');
  const [items, setItems] = useState<ItemDraft[]>([emptyItem()]);
  const [dp, setDp] = useState<number | null>(null);
  const [tenggat, setTenggat] = useState('');
  const [errors, setErrors] = useState<Errors>({});
  const [serverError, setServerError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  const itemSubtotal = (it: ItemDraft) => {
    const qty = Number(it.kuantitas);
    return Number.isInteger(qty) && qty > 0 && it.harga ? qty * it.harga : 0;
  };

  const total = items.reduce((sum, it) => sum + itemSubtotal(it), 0);
  const sisa = Math.max(0, total - (dp ?? 0));

  const updateItem = (idx: number, patch: Partial<ItemDraft>) => {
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
    if (!nama.trim() || nama.trim().length > 100) e.nama_customer = 'Nama pelanggan wajib diisi (maks. 100 karakter)';
    if (!/^\+?[0-9]{8,15}$/.test(kontak.replace(/[\s\-().]/g, ''))) e.no_kontak = 'Nomor kontak wajib diisi dengan benar';

    const itemErrs: ItemErrors[] = items.map((it) => {
      const ie: ItemErrors = {};
      const qty = Number(it.kuantitas);
      if (!it.rincian.trim() || it.rincian.trim().length > 200) {
        ie.rincian_pesanan = 'Rincian pesanan wajib diisi (maks. 200 karakter)';
      }
      if (!Number.isInteger(qty) || qty <= 0) {
        ie.kuantitas = 'Kuantitas harus lebih dari 0';
      }
      if (!it.harga || it.harga <= 0) {
        ie.harga_per_item = 'Harga per item harus lebih dari Rp 0';
      }
      return ie;
    });

    if (total > MAX_RUPIAH && itemErrs[0] && !itemErrs[0].harga_per_item) {
      itemErrs[0].harga_per_item = 'Nominal melebihi batas yang diizinkan.';
    }
    if (itemErrs.some((ie) => Object.keys(ie).length > 0)) {
      e.items = itemErrs;
    }

    if (dp !== null && dp > total && total > 0) e.dp = 'DP tidak boleh negatif atau melebihi total harga';
    if (!tenggat) e.tenggat = 'Tenggat pesanan wajib diisi';
    else if (tenggat < today) e.tenggat = 'Tenggat tidak boleh sebelum tanggal masuk';
    return e;
  };

  const onSubmit = async (ev: FormEvent) => {
    ev.preventDefault();
    if (saving) return;
    setServerError(null);
    const found = validate();
    setErrors(found);
    if (Object.keys(found).length > 0) return;

    const payload: CreatePesananPayload = {
      nama_customer: nama.trim(),
      no_kontak: kontak.trim(),
      items: items.map((it) => ({
        rincian_pesanan: it.rincian.trim(),
        kuantitas: Number(it.kuantitas),
        harga_per_item: it.harga ?? 0,
      })),
      dp: dp ?? 0,
      tenggat,
    };
    setSaving(true);
    try {
      const res = await api.post<ApiResponse<CreatePesananResult>>('/pesanan', payload);
      const hasil = res.data.data;
      navigate(`/pesanan/${hasil.pesanan_id}`, {
        state: { flash: `Pesanan ${hasil.no_pesanan} berhasil disimpan.` },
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
        <h2>Tambah Pesanan</h2>
        <Link to="/pesanan" className="btn btn-secondary">Kembali</Link>
      </div>

      {serverError && <Alert kind="error">{serverError}</Alert>}

      <form className="card form-card" onSubmit={onSubmit} noValidate>
        <div className="form-row">
          <Field label="Nama pelanggan" error={errors.nama_customer}>
            {(id) => <input id={id} className="form-input" maxLength={100} value={nama} onChange={(e) => setNama(e.target.value)} />}
          </Field>
          <Field label="Nomor kontak" error={errors.no_kontak} hint="Contoh: 081234567890">
            {(id) => <input id={id} className="form-input" type="tel" inputMode="tel" value={kontak} onChange={(e) => setKontak(e.target.value)} />}
          </Field>
        </div>

        <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '0.6rem' }}>
          <span className="form-label" style={{ marginBottom: 0 }}>Daftar Item Pesanan ({items.length})</span>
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
                  <span>Item #{idx + 1}</span>
                  {items.length > 1 && (
                    <button type="button" className="btn btn-danger btn-sm" onClick={() => removeItem(idx)}>
                      Hapus
                    </button>
                  )}
                </div>

                <Field label="Rincian pesanan" error={ie.rincian_pesanan}>
                  {(id) => (
                    <textarea
                      id={id}
                      className="form-textarea"
                      rows={2}
                      maxLength={200}
                      value={it.rincian}
                      onChange={(e) => updateItem(idx, { rincian: e.target.value })}
                    />
                  )}
                </Field>

                <div className="form-row">
                  <Field label="Kuantitas" error={ie.kuantitas}>
                    {(id) => (
                      <input
                        id={id}
                        className="form-input"
                        type="number"
                        min={1}
                        step={1}
                        value={it.kuantitas}
                        onChange={(e) => updateItem(idx, { kuantitas: e.target.value })}
                      />
                    )}
                  </Field>
                  <Field label="Harga per item" error={ie.harga_per_item}>
                    {(id) => (
                      <MoneyInput
                        id={id}
                        value={it.harga}
                        onChange={(val) => updateItem(idx, { harga: val })}
                        invalid={Boolean(ie.harga_per_item)}
                      />
                    )}
                  </Field>
                </div>

                <div className="item-box-subtotal">
                  Subtotal item: <strong>{formatRupiah(itemSubtotal(it))}</strong>
                </div>
              </div>
            );
          })}
        </div>

        <div className="form-row">
          <Field label="DP (opsional)" error={errors.dp}>
            {(id) => <MoneyInput id={id} value={dp} onChange={setDp} invalid={Boolean(errors.dp)} />}
          </Field>
          <Field label="Tenggat pesanan" error={errors.tenggat}>
            {(id) => <input id={id} className="form-input" type="date" min={today} value={tenggat} onChange={(e) => setTenggat(e.target.value)} />}
          </Field>
        </div>

        <dl className="summary-box" aria-live="polite">
          <div><dt>Total harga</dt><dd>{formatRupiah(total)}</dd></div>
          <div><dt>Sisa piutang</dt><dd>{formatRupiah(sisa)}</dd></div>
        </dl>

        <div className="toolbar">
          <button type="submit" className="btn btn-primary" disabled={saving}>{saving ? 'Menyimpan...' : 'Simpan pesanan'}</button>
          <Link to="/pesanan" className="btn btn-secondary">Batal</Link>
        </div>
      </form>
    </div>
  );
}
