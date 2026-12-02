# Skrip PlatformIO pasca-builder: hapus seluruh partisi NVS sebelum unggah firmware via Serial
# Tujuan: membersihkan wifi_creds, cache driver WiFi (nvs.net80211), eeprom, serta status NVS lama
# agar SSID/sandi WiFi bawaan dan konfigurasi firmware terbaru benar-benar diterapkan ulang.
# Setel env JWS_KEEP_NVS=1 bila sewaktu-waktu ingin melewati penghapusan NVS.

import csv
import os

Import("env")


def cari_partisi_nvs(target_env):
    """Membaca offset dan ukuran partisi NVS dari berkas tabel partisi PlatformIO."""
    csv_path = target_env.subst("$PARTITIONS_TABLE_CSV")
    if csv_path and os.path.isfile(csv_path):
        with open(csv_path, newline="", encoding="utf-8") as fp:
            for row in csv.reader(fp):
                if not row or row[0].strip().startswith("#"):
                    continue
                if len(row) >= 5 and row[0].strip() == "nvs":
                    return row[3].strip(), row[4].strip()
    return "0x9000", "0x5000"


def hapus_nvs_sebelum_unggah(source, target, env):
    """Menjalankan esptool erase_region pada partisi NVS sebelum unggah Serial."""
    if os.environ.get("JWS_KEEP_NVS") == "1":
        print("JWS_KEEP_NVS=1 aktif: melewati penghapusan partisi NVS.")
        return
    if env.subst("$UPLOAD_PROTOCOL") != "esptool":
        return

    env.AutodetectUploadPort()
    port = env.subst("$UPLOAD_PORT")
    if not port:
        print("Peringatan: UPLOAD_PORT tidak terdeteksi, hapus NVS dibatalkan.")
        env.Exit(1)

    offset, size = cari_partisi_nvs(env)
    print(f"Menghapus seluruh NVS via Serial ({port}) di {offset} ukuran {size}...")
    cmd = env.subst(f'"$PYTHONEXE" "$OBJCOPY" $ERASEFLAGS erase_region {offset} {size}')
    rc = env.Execute(cmd)
    if rc != 0:
        print(f"Gagal menghapus partisi NVS (kode keluar {rc}).")
        env.Exit(rc)


env.AddPreAction("upload", hapus_nvs_sebelum_unggah)
