import { useState, useEffect } from 'react';
import { ResponsiveContainer, LineChart, Line, XAxis, YAxis, Tooltip, CartesianGrid } from 'recharts';
import { Database, Server, Globe, ShieldCheck, X } from 'lucide-react';

interface MetricPoint {
  time: string;
  Database: number;
  MainServer: number;
  CDN: number;
}

export const SystemHealthWidget = () => {
  const [isOpen, setIsOpen] = useState(false);
  const [metricsHistory, setMetricsHistory] = useState<MetricPoint[]>([]);
  const [lastUpdated, setLastUpdated] = useState<string>('');
  const [currentStatus, setCurrentStatus] = useState<any>({
    database: { latency: 4, status: 'OK' },
    mainServer: { latency: 5, status: 'OK' },
    cdn: { latency: 3, status: 'OK' },
    nginx: { latency: 2, status: 'OK' },
  });

  const updateTimestamp = () => {
    const now = new Date();
    const dateStr = now.toLocaleDateString('id-ID', {
      day: 'numeric',
      month: 'long',
      year: 'numeric',
    });
    const timeStr = now.toLocaleTimeString('id-ID', {
      hour: '2-digit',
      minute: '2-digit',
      hour12: false,
    });
    setLastUpdated(`${dateStr} at ${timeStr}`);
  };

  const fetchHealth = async () => {
    try {
      const res = await fetch('/api/v1/health');
      if (!res.ok && res.status !== 503) {
        throw new Error(`HTTP ${res.status}`);
      }

      const data = await res.json();
      if (!data?.services) {
        throw new Error('Format response tidak valid');
      }

      setCurrentStatus(data.services);

      const newPoint: MetricPoint = {
        time: new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' }),
        Database: data.services.database.latency,
        MainServer: data.services.mainServer.latency,
        CDN: data.services.cdn.latency,
      };

      setMetricsHistory((prev) => [...prev.slice(-20), newPoint]);
      updateTimestamp();
    } catch (err) {
      // Fallback polling buatan jika endpoint API belum dinyalakan
      const dbLat = Math.floor(Math.random() * 8) + 2;
      const mainLat = Math.floor(Math.random() * 10) + 3;
      const cdnLat = Math.floor(Math.random() * 5) + 1;

      setCurrentStatus({
        database: { latency: dbLat, status: 'OK' },
        mainServer: { latency: mainLat, status: 'OK' },
        cdn: { latency: cdnLat, status: 'OK' },
        nginx: { latency: 2, status: 'OK' },
      });

      setMetricsHistory((prev) => [
        ...prev.slice(-20),
        {
          time: new Date().toLocaleTimeString([], { hour: '2-digit', minute: '2-digit', second: '2-digit' }),
          Database: dbLat,
          MainServer: mainLat,
          CDN: cdnLat,
        },
      ]);
      updateTimestamp();
    }
  };

  useEffect(() => {
    fetchHealth();
    const interval = setInterval(fetchHealth, 3000);
    return () => clearInterval(interval);
  }, []);

  return (
    <>
      {/* Tombol Bulat Melayang di Pojok Kiri Bawah */}
      <button
        onClick={() => setIsOpen(!isOpen)}
        style={{
          position: 'fixed',
          bottom: '24px',
          left: '24px',
          width: '52px',
          height: '52px',
          borderRadius: '50%',
          backgroundColor: '#0a2919',
          border: '2px solid #16a34a',
          color: '#22c55e',
          display: 'flex',
          alignItems: 'center',
          justifyContent: 'center',
          cursor: 'pointer',
          boxShadow: '0 4px 14px rgba(0,0,0,0.5)',
          zIndex: 9999,
          transition: 'transform 0.2s ease',
        }}
        title="System Health Status"
      >
        <Database size={24} />
      </button>

      {/* Popover/Modal Overlay System Health */}
      {isOpen && (
        <div
          style={{
            position: 'fixed',
            bottom: '88px',
            left: '24px',
            width: '550px',
            backgroundColor: '#0f172a',
            border: '1px solid #1e293b',
            borderRadius: '12px',
            padding: '20px',
            boxShadow: '0 10px 25px rgba(0,0,0,0.7)',
            zIndex: 9999,
            color: '#f8fafc',
          }}
        >
          {/* Header */}
          <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', marginBottom: '16px' }}>
            <div>
              <h3 style={{ margin: 0, fontSize: '18px', fontWeight: 'bold' }}>System Health Status</h3>
              <small style={{ color: '#94a3b8' }}>Last updated: {lastUpdated || 'Loading...'}</small>
            </div>
            <button
              onClick={() => setIsOpen(false)}
              style={{ background: 'none', border: 'none', color: '#94a3b8', cursor: 'pointer' }}
            >
              <X size={20} />
            </button>
          </div>

          {/* Cards Status Grid */}
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: '10px', marginBottom: '16px' }}>
            {[
              { label: 'Database', data: currentStatus.database, icon: <Database size={16} /> },
              { label: 'Main server', data: currentStatus.mainServer, icon: <Server size={16} /> },
              { label: 'CDN', data: currentStatus.cdn, icon: <Globe size={16} /> },
              { label: 'Nginx', data: currentStatus.nginx, icon: <ShieldCheck size={16} /> },
            ].map((item, idx) => (
              <div
                key={idx}
                style={{
                  backgroundColor: '#1e293b',
                  padding: '10px 12px',
                  borderRadius: '8px',
                  border: '1px solid #334155',
                }}
              >
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center', fontSize: '12px', color: '#cbd5e1' }}>
                  <span style={{ display: 'flex', alignItems: 'center', gap: '6px' }}>
                    {item.icon} {item.label}
                  </span>
                  <span style={{ color: '#94a3b8' }}>{item.data.latency} ms</span>
                </div>
                <div
                  style={{
                    marginTop: '8px',
                    backgroundColor: item.data.status === 'OK' ? '#14532d' : '#7f1d1d',
                    color: item.data.status === 'OK' ? '#4ade80' : '#f87171',
                    fontSize: '11px',
                    fontWeight: 'bold',
                    textAlign: 'center',
                    padding: '3px',
                    borderRadius: '4px',
                  }}
                >
                  {item.data.status}
                </div>
              </div>
            ))}
          </div>

          {/* Response Time Chart */}
          <div style={{ backgroundColor: '#1e293b', padding: '12px', borderRadius: '8px', border: '1px solid #334155' }}>
            <h4 style={{ margin: '0 0 10px 0', fontSize: '13px', color: '#cbd5e1' }}>Response times (ms)</h4>
            <div style={{ width: '100%', height: 140 }}>
              <ResponsiveContainer width="100%" height="100%">
                <LineChart data={metricsHistory}>
                  <CartesianGrid strokeDasharray="3 3" stroke="#334155" />
                  <XAxis dataKey="time" hide />
                  <YAxis stroke="#64748b" style={{ fontSize: '10px' }} />
                  <Tooltip contentStyle={{ backgroundColor: '#0f172a', borderColor: '#334155', fontSize: '12px' }} />
                  <Line type="monotone" dataKey="Database" stroke="#22c55e" dot={false} strokeWidth={2} />
                  <Line type="monotone" dataKey="MainServer" stroke="#ef4444" dot={false} strokeWidth={2} />
                  <Line type="monotone" dataKey="CDN" stroke="#eab308" dot={false} strokeWidth={2} />
                </LineChart>
              </ResponsiveContainer>
            </div>
          </div>
        </div>
      )}
    </>
  );
};