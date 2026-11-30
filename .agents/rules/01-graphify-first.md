# Rule: Graphify-First Exploration

Jika `graphify-out/graph.json` ada di workspace:
1. Untuk pertanyaan arsitektur, alur data, atau relasi file, prioritaskan kueri ke graphify (`graphify query "<pertanyaan>"`) atau baca `graphify-out/GRAPH_REPORT.md` sebelum menelusuri file satu per satu.
2. Setelah perubahan kode yang signifikan di-commit, segarkan graf dengan `--update` atau biarkan post-commit hook memperbarui `graphify-out/`.
