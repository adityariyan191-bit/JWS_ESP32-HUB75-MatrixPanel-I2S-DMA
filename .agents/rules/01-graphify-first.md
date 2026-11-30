# Aturan: Eksplorasi Prioritas Graphify

Jika `graphify-out/graph.json` tersedia di ruang kerja:
1. Untuk pertanyaan arsitektur, alur data, atau relasi antarberkas, prioritaskan kueri ke graphify (`graphify query "<pertanyaan>"`) atau baca `graphify-out/GRAPH_REPORT.md` sebelum menelusuri berkas satu per satu.
2. Setelah perubahan kode signifikan selesai di-commit, segarkan graf dengan `--update` atau biarkan hook pasca-commit memperbarui `graphify-out/`.
