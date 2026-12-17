import { useEffect, useState, type FormEvent } from 'react';
import { Link, useNavigate, useParams } from 'react-router-dom';
import { Alert } from '../../components/ui/Alert';
import { Field } from '../../components/ui/Field';
import { MoneyInput } from '../../components/ui/MoneyInput';
import { useApiGet } from '../../hooks/useApiGet';
import { getErrorMessage, getFieldErrors } from '../../lib/errors';
import { formatRupiah, formatTanggal } from '../../lib/format';
import { api } from '../../services/api';
import type { ApiResponse, PesananDetail, UpdatePesananPayload, UpdatePesananResult } from '../../types/api';

const MAX_RUPIAH = 9_999_999_999;

interface ItemDraft {
  rincian: string;
  kuantitas: string;
  harga: number | null;
}

type ItemErrors = Partial<Record<'rincian_pesanan' | 'kuantitas' | 'harga_per_item', string>>;
type Errors = Partial<Record<'nama_customer' | 'no_kontak' | 'tenggat', string>> & {
  items?: ItemErrors[];
};

const emptyItem = (): ItemDraft => ({ rincian: '', kuantitas: '', harga: null });

export function EditPesananPage() {
  const { id } = useParams<{ id: string }>();
  const navigate = useNavigate();
  const { data: d, loading, error, reload } = useApiGet<PesananDetail>(`/pesanan/${id}`);

  const [nama, setNama] = useState('');
  const [kontak, setKontak] = useState('');
  const [items, setItems] = useState<ItemDraft[]>([emptyItem()]);
  const [tenggat, setTenggat] = useState('');
  const [initialized, setInitialized] = useState(false);

  const [errors, setErrors] = useState<Errors>({});
  const [serverError, setServerError] = useState<string | null>(null);
  const [saving, setSaving] = useState(false);

  useEffect(() => {
    if (!d || initialized) return;
    setNama(d.customer.nama_customer);
    setKontak(d.customer.no_kontak);
    setTenggat(d.tenggat);
    setItems(
      d.items.length > 0
        ? d.items.map((it) => ({
            rincian: it.rincian_pesanan,
            kuantitas: String(it.kuantitas),
            harga: it.harga_per_item,
          }))
        : [emptyItem()],
    );
    setInitialized(true);
  }, [d, initialized]);

  if (loading) return <div>Memuat detail pesanan...</div>;
  if (error || !d) {
    return (
      <div>
        <Alert kind="error" onRetry={reload}>{error ?? 'Pesanan tidak ditemukan.'}</Alert>
        <Link to="/pesanan" className="btn btn-secondary">Kembali ke daftar pesanan</Link>
      </div>
    );
  }
  if (!initialized) return <div>Memuat detail pesanan...</div>;

  const itemSubtotal = (it: ItemDraft) => {
    const qty = Number(it.kuantitas);
    return Number.isInteger(qty) && qty > 0 && it.harga ? qty * it.harga : 0;
  };

  const total = items.reduce((sum, it) => sum + itemSubtotal(it), 0);
  const sisa = Math.max(0, total - d.total_dibayar);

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

    if (!tenggat) e.tenggat = 'Tenggat pesanan wajib diisi';
    else if (tenggat < d.tanggal_masuk) e.tenggat = 'Tenggat tidak boleh sebelum tanggal masuk';

    return e;
  };

  const onSubmit = async (ev: FormEvent) => {
    ev.preventDefault();
    if (saving || !id) return;
    setServerError(null);
    const found = validate();
    setErrors(found);
    if (Object.keys(found).length > 0) return;

    if (total < d.total_dibayar) {
      setServerError(
        `Total harga baru (${formatRupiah(total)}) tidak boleh kurang dari jumlah yang sudah dibayar (${formatRupiah(d.total_dibayar)}).`,
      );
      return;
    }

    const payload: UpdatePesananPayload = {
      nama_customer: nama.trim(),
      no_kontak: kontak.trim(),
      items: items.map((it) => ({
        rincian_pesanan: it.rincian.trim(),
        kuantitas: Number(it.kuantitas),
        harga_per_item: it.harga ?? 0,
      })),
      tenggat,
    };

    setSaving(true);
    try {
      const res = await api.put<ApiResponse<UpdatePesananResult>>(`/pesanan/${id}`, payload);
      const hasil = res.data.data;
      navigate(`/pesanan/${hasil.pesanan_id}`, {
        state: { flash: `Pesanan ${hasil.no_pesanan} berhasil diperbarui.` },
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
        <div>
          <h2>Edit Pesanan {d.no_pesanan}</h2>
          <p className="page-subtitle">Tanggal masuk: {formatTanggal(d.tanggal_masuk)}</p>
        </div>
        <Link to={`/pesanan/${d.pesanan_id}`} className="btn btn-secondary">Kembali</Link>
      </div>

      {serverError && <Alert kind="error">{serverError}</Alert>}

      <form className="card form-card" onSubmit={onSubmit} noValidate>
        <div className="form-row">
          <Field label="Nama pelanggan" error={errors.nama_customer}>
            {(fid) => <input id={fid} className="form-input" maxLength={100} value={nama} onChange={(e) => setNama(e.target.value)} />}
          </Field>
          <Field label="Nomor kontak" error={errors.no_kontak} hint="Contoh: 081234567890">
            {(fid) => <input id={fid} className="form-input" type="tel" inputMode="tel" value={kontak} onChange={(e) => setKontak(e.target.value)} />}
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
                  {(fid) => (
                    <textarea
                      id={fid}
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
                    {(fid) => (
                      <input
                        id={fid}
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
                    {(fid) => (
                      <MoneyInput
                        id={fid}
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
          <Field label="Tenggat pesanan" error={errors.tenggat}>
            {(fid) => <input id={fid} className="form-input" type="date" min={d.tanggal_masuk} value={tenggat} onChange={(e) => setTenggat(e.target.value)} />}
          </Field>
        </div>

        <dl className="summary-box" aria-live="polite">
          <div><dt>Total harga</dt><dd>{formatRupiah(total)}</dd></div>
          <div><dt>Sudah dibayar</dt><dd>{formatRupiah(d.total_dibayar)}</dd></div>
          <div><dt>Sisa piutang</dt><dd>{formatRupiah(sisa)}</dd></div>
        </dl>

        <div className="toolbar">
          <button type="submit" className="btn btn-primary" disabled={saving}>{saving ? 'Menyimpan...' : 'Simpan perubahan'}</button>
          <Link to={`/pesanan/${d.pesanan_id}`} className="btn btn-secondary">Batal</Link>
        </div>
      </form>
    </div>
  );
}

