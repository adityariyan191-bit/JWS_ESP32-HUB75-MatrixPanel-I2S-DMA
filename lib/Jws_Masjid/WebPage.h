#pragma once

#include <Arduino.h>

const char WEB_PAGE_HTML[] PROGMEM = R"rawliteral(
<!DOCTYPE html>
<html lang="id">
<head>
    <meta charset="UTF-8">
    <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
    <title>JWS Al-Barokah - Smart Controller</title>
    <link href="https://fonts.googleapis.com/css2?family=Outfit:wght@300;400;600;800&display=swap" rel="stylesheet">
    <style>
        :root {
            --bg: #060a16;
            --card: rgba(16, 24, 48, 0.7);
            --card-hover: rgba(24, 32, 64, 0.85);
            --border: rgba(255, 255, 255, 0.08);
            --text: #f1f5f9;
            --muted: #94a3b8;
            --accent: #38bdf8;
            --accent-glow: rgba(56, 189, 248, 0.35);
            --accent-hover: #0ea5e9;
            --success: #22c55e;
            --danger: #ef4444;
            --nav-bg: rgba(15, 23, 42, 0.85);
            --panel-bg: rgba(0, 0, 0, 0.3);
        }

        * {
            box-sizing: border-box;
            margin: 0;
            padding: 0;
            font-family: 'Outfit', sans-serif;
            -webkit-tap-highlight-color: transparent;
        }

        body {
            background: var(--bg);
            color: var(--text);
            min-height: 100vh;
            display: flex;
            flex-direction: column;
            align-items: center;
            padding: 1rem;
            padding-bottom: 5rem; /* Space for mobile nav */
            overflow-x: hidden;
            background-image: 
                radial-gradient(circle at 10% 20%, rgba(56, 189, 248, 0.08) 0%, transparent 40%),
                radial-gradient(circle at 90% 80%, rgba(34, 197, 94, 0.05) 0%, transparent 40%);
        }

        .header {
            text-align: center;
            margin-bottom: 2rem;
            width: 100%;
            max-width: 800px;
        }

        .header h1 {
            font-size: 2.5rem;
            font-weight: 800;
            letter-spacing: -1px;
            background: linear-gradient(135deg, #38bdf8, #22c55e);
            -webkit-background-clip: text;
            -webkit-text-fill-color: transparent;
            margin-bottom: 4px;
        }

        .header p {
            color: var(--muted);
            font-size: 0.95rem;
            font-weight: 400;
        }

        /* Nav Tabs Desktop */
        .nav-container {
            display: flex;
            gap: 10px;
            background: var(--nav-bg);
            padding: 8px;
            border-radius: 20px;
            margin-bottom: 2rem;
            border: 1px solid var(--border);
            backdrop-filter: blur(20px);
            width: 100%;
            max-width: 800px;
            justify-content: center;
        }

        .nav-tab {
            padding: 12px 24px;
            border-radius: 14px;
            cursor: pointer;
            font-weight: 600;
            color: var(--muted);
            transition: all 0.4s cubic-bezier(0.23, 1, 0.32, 1);
            flex: 1;
            text-align: center;
            font-size: 0.9rem;
            display: flex;
            align-items: center;
            justify-content: center;
            gap: 8px;
        }

        .nav-tab.active {
            background: var(--accent);
            color: #000;
            box-shadow: 0 8px 16px var(--accent-glow);
            transform: translateY(-1px);
        }

        /* Mobile Bottom Nav */
        .mobile-nav {
            display: none;
            position: fixed;
            bottom: 0;
            left: 0;
            right: 0;
            background: var(--nav-bg);
            backdrop-filter: blur(25px);
            border-top: 1px solid var(--border);
            padding: 0.8rem 0.5rem;
            z-index: 1000;
            justify-content: space-around;
        }

        .m-nav-item {
            display: flex;
            flex-direction: column;
            align-items: center;
            gap: 4px;
            color: var(--muted);
            font-size: 0.7rem;
            font-weight: 600;
            transition: all 0.3s;
            flex: 1;
        }

        .m-nav-item i {
            font-size: 1.4rem;
        }

        .m-nav-item.active {
            color: var(--accent);
        }

        /* Views */
        .view-section {
            display: none;
            width: 100%;
            max-width: 1000px;
            animation: slideUp 0.5s cubic-bezier(0.23, 1, 0.32, 1) forwards;
        }

        .view-section.active {
            display: flex;
            gap: 1.5rem;
            flex-direction: row;
        }

        @keyframes slideUp {
            from { opacity: 0; transform: translateY(20px); }
            to { opacity: 1; transform: translateY(0); }
        }

        /* Sidebar Desktop */
        .sidebar {
            width: 220px;
            flex-shrink: 0;
            display: flex;
            flex-direction: column;
            gap: 8px;
            position: sticky;
            top: 2rem;
            align-self: flex-start;
        }

        .sidebar-item {
            padding: 14px;
            border-radius: 12px;
            cursor: pointer;
            font-size: 0.95rem;
            color: var(--muted);
            transition: all 0.3s;
            border: 1px solid transparent;
            display: flex;
            align-items: center;
            gap: 12px;
        }

        .sidebar-item:hover {
            background: rgba(255, 255, 255, 0.03);
            color: var(--text);
        }

        .sidebar-item.active {
            background: var(--card);
            color: var(--accent);
            border-color: var(--border);
            font-weight: 600;
        }

        /* Content area */
        .content-area {
            flex: 1;
            display: flex;
            flex-direction: column;
            gap: 1.5rem;
        }

        /* Dashboard Highlights */
        .dash-grid {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(280px, 1fr));
            gap: 1.2rem;
            width: 100%;
        }

        .clock-card {
            background: linear-gradient(135deg, rgba(56, 189, 248, 0.15), rgba(6, 10, 22, 0.4));
            border: 1px solid var(--accent-glow);
            text-align: center;
            padding: 2.5rem 1rem;
            border-radius: 24px;
        }

        .clock-time {
            font-size: 4rem;
            font-weight: 800;
            color: var(--text);
            line-height: 1;
            margin-bottom: 8px;
            text-shadow: 0 0 20px var(--accent-glow);
            font-variant-numeric: tabular-nums;
        }

        .clock-date {
            color: var(--accent);
            font-size: 1.1rem;
            font-weight: 600;
        }

        .prayer-next {
            background: var(--card);
            border-radius: 24px;
            padding: 1.5rem;
            display: flex;
            flex-direction: column;
            justify-content: center;
            align-items: center;
            gap: 10px;
            border: 1px solid var(--border);
        }

        .prayer-name {
            font-size: 1.4rem;
            font-weight: 800;
            color: var(--success);
        }

        .prayer-countdown {
            font-size: 2.2rem;
            font-weight: 700;
            color: var(--text);
            font-variant-numeric: tabular-nums;
        }

        .status-pill {
            display: inline-flex;
            align-items: center;
            gap: 6px;
            padding: 4px 12px;
            background: rgba(34, 197, 94, 0.15);
            color: var(--success);
            border-radius: 100px;
            font-size: 0.75rem;
            font-weight: 700;
            text-transform: uppercase;
        }

        /* Cards */
        .card {
            background: var(--card);
            backdrop-filter: blur(20px);
            border: 1px solid var(--border);
            border-radius: 20px;
            padding: 1.6rem;
            box-shadow: 0 10px 25px -5px rgba(0, 0, 0, 0.3);
            transition: all 0.3s ease;
        }

        .card:hover { border-color: rgba(56, 189, 248, 0.3); }

        .card h2 {
            font-size: 1.25rem;
            font-weight: 700;
            margin-bottom: 1.4rem;
            display: flex;
            align-items: center;
            gap: 10px;
        }

        .form-group { margin-bottom: 1.2rem; }
        .form-group label {
            display: block;
            font-size: 0.85rem;
            color: var(--muted);
            margin-bottom: 0.5rem;
            font-weight: 600;
        }

        .form-control {
            width: 100%;
            background: var(--panel-bg);
            border: 1.5px solid var(--border);
            color: var(--text);
            padding: 0.8rem 1rem;
            border-radius: 12px;
            font-size: 1rem;
            outline: none;
            transition: all 0.3s;
        }

        .form-control:focus {
            border-color: var(--accent);
            box-shadow: 0 0 0 4px var(--accent-glow);
            background: rgba(0,0,0,0.5);
        }

        /* Buttons */
        .btn {
            display: inline-flex;
            align-items: center;
            justify-content: center;
            background: var(--accent);
            color: #000;
            border: none;
            padding: 0.9rem 1.8rem;
            border-radius: 14px;
            font-weight: 700;
            font-size: 1rem;
            cursor: pointer;
            transition: all 0.3s cubic-bezier(0.175, 0.885, 0.32, 1.275);
            gap: 10px;
        }

        .btn:hover { transform: translateY(-2px); box-shadow: 0 8px 20px var(--accent-glow); }
        .btn:active { transform: translateY(0); }
        .btn.secondary { background: rgba(255, 255, 255, 0.05); color: var(--text); border: 1px solid var(--border); }
        .btn.full { width: 100%; }

        /* Loader */
        .loader {
            display: none;
            width: 20px;
            height: 20px;
            border: 3px solid rgba(0,0,0,0.2);
            border-radius: 50%;
            border-top-color: #000;
            animation: spin 0.8s linear infinite;
        }
        @keyframes spin { to { transform: rotate(360deg); } }

        /* Grid Layouts */
        .grid-2 { display: grid; grid-template-columns: 1fr 1fr; gap: 15px; }
        .grid-3 { display: grid; grid-template-columns: repeat(3, 1fr); gap: 12px; }

        /* Mobile Adjustments */
        @media (max-width: 800px) {
            .view-section.active { flex-direction: column; }
            .sidebar { display: none; }
            .nav-container { display: none; }
            .mobile-nav { display: flex; }
            .header h1 { font-size: 2rem; }
            .dash-grid { grid-template-columns: 1fr; }
            .clock-time { font-size: 3.2rem; }
        }

        /* Style Controls (Pesan) */
        .style-ctrls {
            display: grid;
            grid-template-columns: repeat(auto-fit, minmax(140px, 1fr));
            gap: 12px;
            margin-top: 12px;
            padding: 15px;
            background: rgba(0,0,0,0.2);
            border-radius: 16px;
            border: 1px solid var(--border);
        }

        /* Toast Notifications */
        .toast-container { position: fixed; top: 20px; right: 20px; left: 20px; z-index: 2000; pointer-events: none; }
        .toast {
            background: #1e293b;
            color: #fff;
            padding: 1rem 1.5rem;
            border-radius: 16px;
            margin-bottom: 10px;
            box-shadow: 0 20px 25px -5px rgba(0, 0, 0, 0.5);
            display: flex;
            align-items: center;
            gap: 12px;
            transform: translateY(-100px);
            opacity: 0;
            transition: all 0.5s cubic-bezier(0.23, 1, 0.32, 1);
            border-left: 4px solid var(--accent);
        }
        .toast.success { border-left-color: var(--success); }
        .toast.error { border-left-color: var(--danger); }
        .toast.show { transform: translateY(0); opacity: 1; }

        /* Audio Controls Overlay UI */
        .playlist-grid {
            display: grid;
            grid-template-columns: repeat(auto-fill, minmax(110px, 1fr));
            gap: 10px;
        }
        .audio-btn {
            background: rgba(255,255,255,0.03);
            border: 1px solid var(--border);
            padding: 12px 8px;
            border-radius: 14px;
            color: var(--text);
            cursor: pointer;
            transition: all 0.2s;
            text-align: center;
        }
        .audio-btn:hover { background: var(--card-hover); border-color: var(--accent); }
    </style>
</head>
<body>

    <div class="header">
        <div class="status-pill"><span id="conn-dot" style="width:8px;height:8px;background:var(--success);border-radius:50%"></span> Online</div>
        <h1>JWS Al-Barokah</h1>
        <p id="system-subtitle">Masjid Al-Barokah Smart Controller</p>
    </div>

    <!-- Desktop Nav -->
    <div class="nav-container">
        <div class="nav-tab active" onclick="switchMainTab(this,'homeView')">🏠 Beranda</div>
        <div class="nav-tab" onclick="switchMainTab(this,'displayView')">⚙️ Pengaturan</div>
        <div class="nav-tab" onclick="switchMainTab(this,'audioView');syncAudio()">🎵 Audio</div>
        <div class="nav-tab" onclick="switchMainTab(this,'systemView')">📡 Sistem</div>
    </div>

    <!-- Mobile Nav -->
    <div class="mobile-nav">
        <div class="m-nav-item active" onclick="switchMainTab(this,'homeView')"><span>🏠</span><span>Home</span></div>
        <div class="m-nav-item" onclick="switchMainTab(this,'displayView')"><span>⚙️</span><span>Setel</span></div>
        <div class="m-nav-item" onclick="switchMainTab(this,'audioView');syncAudio()"><span>🎵</span><span>Audio</span></div>
        <div class="m-nav-item" onclick="switchMainTab(this,'systemView')"><span>📡</span><span>Sistem</span></div>
    </div>

    <!-- ==================== HOME VIEW ==================== -->
    <div id="homeView" class="view-section active">
        <div class="content-area">
            <div class="dash-grid">
                <div class="clock-card">
                    <div class="clock-time" id="live-clock">00:00:00</div>
                    <div class="clock-date" id="live-date">...</div>
                    <div style="margin-top:10px; font-size:0.9rem; color:var(--muted)" id="live-hijri">...</div>
                </div>
                <div class="prayer-next">
                    <span style="font-size:0.8rem; color:var(--muted); text-transform:uppercase; letter-spacing:1px">Sholat Berikutnya</span>
                    <div class="prayer-name" id="next-prayer-name">-</div>
                    <div class="prayer-countdown" id="prayer-timer">00:00:00</div>
                    <div style="font-size:0.85rem; color:var(--muted)" id="next-prayer-time">Pukul --:--</div>
                </div>
            </div>

            <div class="card">
                <h2>📈 Status Perangkat</h2>
                <div class="grid-2">
                    <div style="padding:15px; background:rgba(0,0,0,0.2); border-radius:15px; border:1px solid var(--border)">
                        <div style="font-size:0.75rem; color:var(--muted)">Uptime</div>
                        <div style="font-size:1.1rem; font-weight:700; color:var(--accent)" id="dash-uptime">...</div>
                    </div>
                    <div style="padding:15px; background:rgba(0,0,0,0.2); border-radius:15px; border:1px solid var(--border)">
                        <div style="font-size:0.75rem; color:var(--muted)">Memori Bebas</div>
                        <div style="font-size:1.1rem; font-weight:700; color:var(--success)" id="dash-heap">...</div>
                    </div>
                </div>
            </div>
        </div>
    </div>

    <!-- ==================== DISPLAY SETTINGS VIEW ==================== -->
    <div id="displayView" class="view-section">
        <div class="sidebar">
            <div class="sidebar-item active" onclick="switchSub(this,'sub-lokasi')">🌍 Lokasi & Waktu</div>
            <div class="sidebar-item" onclick="switchSub(this,'sub-tampilan')">⚙️ Tampilan</div>
            <div class="sidebar-item" onclick="switchSub(this,'sub-sholat')">⏱️ Waktu Sholat</div>
            <div class="sidebar-item" onclick="switchSub(this,'sub-iqomah')">⏳ Jeda Iqomah</div>
            <div class="sidebar-item" onclick="switchSub(this,'sub-pesan')">💬 Pesan & Info</div>
        </div>

        <div class="content-area">
            <!-- Lokasi -->
            <div id="sub-lokasi" class="sub-section active">
                <div class="card">
                    <h2>🌍 Lokasi & Zona Waktu</h2>
                    <div class="grid-2">
                        <div class="form-group"><label>Latitude</label><input type="number" step="0.0000001" class="form-control" id="latitude"></div>
                        <div class="form-group"><label>Longitude</label><input type="number" step="0.0000001" class="form-control" id="longitude"></div>
                    </div>
                    <div class="grid-2">
                        <div class="form-group"><label>Altitude (m)</label><input type="number" class="form-control" id="altitude"></div>
                        <div class="form-group"><label>Zona Waktu (GMT+)</label><input type="number" class="form-control" id="zonawaktu"></div>
                    </div>
                    <div class="btn-row">
                        <button class="btn full" onclick="saveFields(['latitude','longitude','altitude','zonawaktu'],this)">💾 Simpan Lokasi</button>
                    </div>
                </div>
            </div>

            <!-- Tampilan -->
            <div id="sub-tampilan" class="sub-section">
                <div class="card">
                    <h2>⚙️ Tampilan & Koreksi</h2>
                    <div class="form-group"><label>Kecerahan (0-255)</label><input type="range" min="0" max="255" class="form-control" id="kecerahan" onchange="updateBrightness(this.value)"></div>
                    <div class="grid-2">
                        <div class="form-group"><label>Ikhtiyati</label><input type="number" class="form-control" id="ihyati"></div>
                        <div class="form-group"><label>Koreksi Hijriah</label><input type="number" class="form-control" id="ch"></div>
                    </div>
                    <div class="form-group">
                        <label>Buzzer</label>
                        <select class="form-control" id="buzzer">
                            <option value="0">Nonaktif</option>
                            <option value="1">Aktif</option>
                        </select>
                    </div>
                    <button class="btn full" onclick="saveFields(['kecerahan','ihyati','ch','buzzer'],this)">💾 Simpan Tampilan</button>
                </div>
            </div>

            <!-- Sholat -->
            <div id="sub-sholat" class="sub-section">
                <div class="card">
                    <h2>⏱️ Waktu Sholat</h2>
                    <div class="grid-2">
                        <div class="form-group"><label>Lama Sholat</label><input type="number" class="form-control" id="SO"></div>
                        <div class="form-group"><label>Lama Jum'at</label><input type="number" class="form-control" id="JM"></div>
                    </div>
                    <div class="grid-3">
                        <div class="form-group"><label>K1 (Subuh)</label><input type="number" class="form-control" id="k1"></div>
                        <div class="form-group"><label>K4 (Dzuhur)</label><input type="number" class="form-control" id="k4"></div>
                        <div class="form-group"><label>K5 (Ashar)</label><input type="number" class="form-control" id="k5"></div>
                    </div>
                    <div class="grid-2">
                        <div class="form-group"><label>K6 (Maghrib)</label><input type="number" class="form-control" id="k6"></div>
                        <div class="form-group"><label>K7 (Isya)</label><input type="number" class="form-control" id="k7"></div>
                    </div>
                    <button class="btn full" onclick="saveFields(['SO','JM','k1','k4','k5','k6','k7'],this)">💾 Simpan Waktu</button>
                </div>
            </div>

            <!-- Iqomah -->
            <div id="sub-iqomah" class="sub-section">
                <div class="card">
                    <h2>⏳ Jeda Iqomah (Menit)</h2>
                    <div class="grid-3">
                        <div class="form-group"><label>Subuh</label><input type="number" class="form-control" id="iqom1"></div>
                        <div class="form-group"><label>Dzuhur</label><input type="number" class="form-control" id="iqom4"></div>
                        <div class="form-group"><label>Ashar</label><input type="number" class="form-control" id="iqom5"></div>
                    </div>
                    <div class="grid-2">
                        <div class="form-group"><label>Maghrib</label><input type="number" class="form-control" id="iqom6"></div>
                        <div class="form-group"><label>Isya</label><input type="number" class="form-control" id="iqom7"></div>
                    </div>
                    <button class="btn full" onclick="saveFields(['iqom1','iqom4','iqom5','iqom6','iqom7'],this)">💾 Simpan Iqomah</button>
                </div>
            </div>

            <!-- Pesan -->
            <div id="sub-pesan" class="sub-section">
                <div class="card">
                    <h2>💬 Pesan Informasi</h2>
                    <div class="form-group">
                        <label>Pesan Spesial</label>
                        <textarea class="form-control" id="pesan_bulan" maxlength="69"></textarea>
                        <div id="ctrl_pesan"></div>
                    </div>
                    <div class="form-group">
                        <label>Info Berjalan 1</label>
                        <textarea class="form-control" id="info1" maxlength="139"></textarea>
                        <div id="ctrl_i1"></div>
                    </div>
                    <div class="form-group">
                        <label>Info Berjalan 2</label>
                        <textarea class="form-control" id="info2" maxlength="139"></textarea>
                        <div id="ctrl_i2"></div>
                    </div>
                    <button class="btn full" onclick="savePesan(this)">💾 Simpan Semua Pesan</button>
                </div>
            </div>
        </div>
    </div>

    <!-- ==================== AUDIO VIEW ==================== -->
    <div id="audioView" class="view-section">
        <div class="content-area">
            <div class="card">
                <h2>🔊 Volume & Kontrol</h2>
                <div class="form-group">
                    <label>Volume (0-30): <span id="vol-val">20</span></label>
                    <input type="range" min="0" max="30" value="20" class="form-control" id="audio_vol" oninput="document.getElementById('vol-val').textContent=this.value" onchange="setVolume(this.value)">
                </div>
                <div class="playlist-grid">
                    <div class="audio-btn" onclick="playTrack(1)">▶️ Qori</div>
                    <div class="audio-btn" onclick="playTrack(2)">▶️ Tarkhim</div>
                    <div class="audio-btn" onclick="playTrack(3)">▶️ Adzan 1</div>
                    <div class="audio-btn" onclick="playTrack(4)">▶️ Adzan 2</div>
                    <div class="audio-btn" style="color:var(--danger)" onclick="stopTrack()">⏹ STOP</div>
                </div>
            </div>
            
            <div class="card">
                <h2>🕌 Jadwal Audio Otomatis</h2>
                <div style="overflow-x:auto">
                    <table style="width:100%; border-collapse:collapse; font-size:0.85rem">
                        <thead>
                            <tr style="text-align:left; color:var(--muted)">
                                <th style="padding:10px">Waktu</th>
                                <th>Qori</th>
                                <th>Tarh</th>
                                <th>Adzn</th>
                                <th>Iqom</th>
                            </tr>
                        </thead>
                        <tbody id="audio_prayer_list"></tbody>
                    </table>
                </div>
                <button class="btn full" style="margin-top:1.5rem" onclick="saveAudioSettings()">💾 Simpan Jadwal Audio</button>
            </div>
        </div>
    </div>

    <!-- ==================== SYSTEM VIEW ==================== -->
    <div id="systemView" class="view-section">
        <div class="content-area">
            <div class="card">
                <h2>📡 Jaringan WiFi</h2>
                <div class="form-group"><label>SSID WiFi</label><input type="text" class="form-control" id="ssid" maxlength="31"></div>
                <div class="form-group"><label>Password</label><input type="password" class="form-control" id="password" maxlength="63"></div>
                <div class="form-group">
                    <label>Sembunyikan WiFi</label>
                    <select class="form-control" id="hide_ssid">
                        <option value="0">Tampilkan</option>
                        <option value="1">Sembunyikan</option>
                    </select>
                </div>
            </div>

            <div class="card">
                <h2>💡 Panel LED & Hardware</h2>
                <div class="grid-3">
                    <div class="form-group"><label>Lebar</label><input type="number" class="form-control" id="panel_width"></div>
                    <div class="form-group"><label>Tinggi</label><input type="number" class="form-control" id="panel_height"></div>
                    <div class="form-group"><label>Jumlah</label><input type="number" class="form-control" id="panel_count"></div>
                </div>
                <div class="form-group">
                    <label>Tipe PCB</label>
                    <select class="form-control" id="pcb_config">
                        <option value="1">Tipe A</option>
                        <option value="2">Tipe B</option>
                    </select>
                </div>
                <p style="font-size:0.8rem; color:var(--danger); margin-bottom:1rem">⚠️ Perangkat akan Restart setelah disimpan.</p>
                <button class="btn full" onclick="saveSystem()">💾 Simpan & Restart</button>
            </div>

            <div class="card">
                <h2>⬆️ Update Firmware</h2>
                <input type="file" id="otaFile" accept=".bin" class="form-control" style="margin-bottom:10px">
                <button class="btn full" id="otaBtn" onclick="startOTA()">⬆️ Upload Firmware</button>
                <div id="otaProgress" style="display:none; margin-top:15px">
                    <div style="height:8px; background:rgba(255,255,255,0.1); border-radius:10px; overflow:hidden">
                        <div id="otaBar" style="width:0%; height:100%; background:var(--accent)"></div>
                    </div>
                    <p id="otaStatus" style="font-size:0.8rem; margin-top:5px; text-align:center">Mengunggah...</p>
                </div>
            </div>
        </div>
    </div>

    <div class="toast-container" id="toastContainer"></div>

    <script>
        // --- Helper: Render Styling Controls for Messages ---
        function renderStyleCtrls(prefix) {
            return `
            <div class="style-ctrls">
                <div><label>Warna</label><input type="color" class="form-control" id="${prefix}_clr_h" onchange="updateHexTo565('${prefix}')" style="height:40px; padding:2px"></div>
                <input type="hidden" id="${prefix}_clr">
                <div><label>Font</label>
                    <select class="form-control" id="${prefix}_fnt">
                        <option value="1">Tahoma 8</option><option value="0">Tahoma 5</option>
                        <option value="2">Digital</option><option value="3">Font 5x7</option>
                    </select>
                </div>
                <div><label>Efek</label>
                    <select class="form-control" id="${prefix}_eff">
                        <option value="0">Geser</option><option value="1">Diam</option><option value="2">Kedip</option>
                    </select>
                </div>
                <div class="grid-2">
                    <label class="btn secondary" style="padding:10px; font-size:0.8rem"><input type="checkbox" id="${prefix}_bld"> B</label>
                    <label class="btn secondary" style="padding:10px; font-size:0.8rem"><input type="checkbox" id="${prefix}_itl"> I</label>
                </div>
            </div>`;
        }
        document.getElementById('ctrl_pesan').innerHTML = renderStyleCtrls('pesan');
        document.getElementById('ctrl_i1').innerHTML = renderStyleCtrls('i1');
        document.getElementById('ctrl_i2').innerHTML = renderStyleCtrls('i2');

        // --- Navigation ---
        function switchMainTab(el, viewId) {
            document.querySelectorAll('.view-section').forEach(v => v.classList.remove('active'));
            document.querySelectorAll('.nav-tab, .m-nav-item').forEach(t => t.classList.remove('active'));
            document.getElementById(viewId).classList.add('active');
            
            // Highlight both desktop and mobile tab buttons
            const tabName = el.textContent.trim().split(' ').pop();
            document.querySelectorAll('.nav-tab, .m-nav-item').forEach(btn => {
                if (btn.textContent.includes(tabName)) btn.classList.add('active');
            });
            window.scrollTo({top: 0, behavior: 'smooth'});
        }

        function switchSub(el, subId) {
            document.querySelectorAll('.sub-section').forEach(s => s.classList.remove('active'));
            document.querySelectorAll('.sidebar-item').forEach(s => s.classList.remove('active'));
            document.getElementById(subId).classList.add('active');
            el.classList.add('active');
        }

        // --- Toast ---
        function showToast(msg, type='success') {
            const container = document.getElementById('toastContainer');
            const t = document.createElement('div');
            t.className = `toast ${type}`;
            t.innerHTML = `<span>${type==='success'?'✅':'❌'}</span> <span>${msg}</span>`;
            container.appendChild(t);
            setTimeout(() => t.classList.add('show'), 10);
            setTimeout(() => { t.classList.remove('show'); setTimeout(() => t.remove(), 500); }, 3500);
        }

        // --- Real-time Dashboard Logic ---
        let prayerData = [];
        async function updateDashboard() {
            try {
                const r = await fetch('/api/info');
                if (!r.ok) throw new Error();
                const d = await r.json();
                
                document.getElementById('conn-dot').style.background = 'var(--success)';
                document.getElementById('dash-uptime').textContent = formatSeconds(d.uptime || 0);
                document.getElementById('dash-heap').textContent = ((d.free_heap||0)/1024).toFixed(1) + ' KB';
                document.getElementById('live-hijri').textContent = d.h_str + (d.j_str ? ' / ' + d.j_str : '');
                
                if (d.prayers) {
                    prayerData = d.prayers;
                    calculateNextPrayer();
                }
                
                updateClock();
            } catch(e) { 
                document.getElementById('conn-dot').style.background = 'var(--danger)'; 
            }
        }

        function calculateNextPrayer() {
            if (!prayerData.length) return;
            const now = new Date();
            const currFloat = now.getHours() + now.getMinutes()/60 + now.getSeconds()/3600;
            
            // Find next prayer (skip Imsak/Terbit/Dhuha if desired, but here we show Subuh, Dzuhur, Ashar, Maghrib, Isya)
            // Major prayers indices: 1, 4, 5, 6, 7
            const majorIndices = [1, 4, 5, 6, 7];
            let next = null;
            
            for (let idx of majorIndices) {
                if (prayerData[idx].t > currFloat) {
                    next = prayerData[idx];
                    break;
                }
            }
            
            // If all passed, next is tomorrow's Subuh
            if (!next) {
                next = {...prayerData[1]};
                next.isTomorrow = true;
            }
            
            document.getElementById('next-prayer-name').textContent = next.n;
            document.getElementById('next-prayer-time').textContent = 'Pukul ' + formatFloatTime(next.t);
            
            // Countdown
            let diff = (next.t - currFloat) * 3600;
            if (next.isTomorrow) diff += 24 * 3600;
            
            if (diff < 0) diff = 0;
            document.getElementById('prayer-timer').textContent = formatSeconds(Math.floor(diff));
        }

        function formatFloatTime(f) {
            const h = Math.floor(f);
            const m = Math.floor((f - h) * 60);
            return h.toString().padStart(2,'0') + ':' + m.toString().padStart(2,'0');
        }

        function updateClock() {
            const now = new Date();
            document.getElementById('live-clock').textContent = now.toLocaleTimeString('en-GB');
            const options = { weekday: 'long', year: 'numeric', month: 'long', day: 'numeric' };
            document.getElementById('live-date').textContent = now.toLocaleDateString('id-ID', options);
            if (prayerData.length) calculateNextPrayer();
        }

        function formatSeconds(s) {
            const h = Math.floor(s/3600), m = Math.floor((s%3600)/60), sec = s%60;
            return `${h}j ${m}m ${sec}d`;
        }

        // --- Settings Sync ---
        async function syncSettings() {
            try {
                const r = await fetch('/api/settings');
                const d = await r.json();
                for (const k in d) {
                    const el = document.getElementById(k);
                    if (el) k.endsWith('_clr') ? update565ToHex(k.replace('_clr',''), d[k]) : el.value = d[k];
                }
            } catch(e) {}
        }

        // --- Color Conversion ---
        function updateHexTo565(p) {
            const hex = document.getElementById(p + '_clr_h').value;
            const r = parseInt(hex.substring(1,3), 16), g = parseInt(hex.substring(3,5), 16), b = parseInt(hex.substring(5,7), 16);
            document.getElementById(p + '_clr').value = ((r&0xF8)<<8)|((g&0xFC)<<3)|(b>>3);
        }
        function update565ToHex(p, val) {
            const r = ((val>>11)&0x1F)<<3, g = ((val>>5)&0x3F)<<2, b = (val&0x1F)<<3;
            const hex = "#" + ((1<<24)+(r<<16)+(g<<8)+b).toString(16).slice(1);
            document.getElementById(p+'_clr_h').value = hex;
            document.getElementById(p+'_clr').value = val;
        }

        // --- Save Fields ---
        async function saveFields(fields, btn) {
            const payload = {};
            fields.forEach(f => {
                const el = document.getElementById(f);
                if (el) payload[f] = Number(el.value);
            });
            try {
                const r = await fetch('/api/settings', { method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(payload) });
                r.ok ? showToast('Pengaturan disimpan') : showToast('Gagal menyimpan','error');
            } catch(e) { showToast('Koneksi gagal','error'); }
        }

        // --- API Controls ---
        function setVolume(v) { fetch('/api/volume', {method:'POST', body: JSON.stringify({vol: parseInt(v)}), headers:{'Content-Type':'application/json'}}); }
        function playTrack(t) { fetch('/api/play', {method:'POST', body: JSON.stringify({track:t}), headers:{'Content-Type':'application/json'}}); }
        function stopTrack() { fetch('/api/stop', {method:'POST'}); }
        
        async function saveSystem() {
            const payload = {
                ssid: document.getElementById('ssid').value,
                password: document.getElementById('password').value,
                hide_ssid: Number(document.getElementById('hide_ssid').value),
                panel_width: Number(document.getElementById('panel_width').value),
                panel_height: Number(document.getElementById('panel_height').value),
                panel_count: Number(document.getElementById('panel_count').value),
                pcb_config: Number(document.getElementById('pcb_config').value)
            };
            try {
                const r = await fetch('/api/system', { method: 'POST', headers: {'Content-Type': 'application/json'}, body: JSON.stringify(payload) });
                if (r.ok) { showToast('Sistem Restarting...'); setTimeout(() => location.reload(), 10000); }
            } catch(e) {}
        }

        // --- Init ---
        setInterval(updateDashboard, 5000);
        setInterval(updateClock, 1000);
        setInterval(syncSettings, 30000); // Auto-sync settings every 30 seconds
        syncSettings();
        updateDashboard();
    </script>
</body>
</html>
)rawliteral";
