# AGENTS.md - Aplikasi Catatan Keuangan Harian (Expense Tracker)

## 1. Deskripsi & Tech Stack
- **Aplikasi:** Expense Tracker (Pencatatan Pemasukan & Pengeluaran Harian)
- **Tim:** Amelia Fitriani & Intan Tri Hapsari
- **Framework:** Flutter (Dart)
- **Backend:** Firebase Authentication (Email/Password) & Cloud Firestore
- **State Management:** Sederhana & mudah dipahami (`setState` / `Provider`)
- **Bahasa Antarmuka:** Gunakan Bahasa Indonesia untuk seluruh tampilan UI dan pesan error.

## 2. Aturan Arsitektur & Folder
- `lib/models/` : Model data (`user_model.dart`, `category_model.dart`, `transaction_model.dart`)
- `lib/services/` : Logika Firebase (`auth_service.dart`, `firestore_service.dart`)
- `lib/screens/` : Halaman UI (`login_page.dart`, `register_page.dart`, `dashboard_page.dart`, `transaction_form_page.dart`, `category_page.dart`)
- `lib/widgets/` : Komponen UI yang bisa dipakai ulang

## 3. Aturan Validasi & Keamanan
- Setiap query Firestore wajib memfilter berdasarkan `user_id` pengguna yang sedang login.
- Input nominal harus berupa angka positif (> 0).
- Judul, tipe, kategori, dan tanggal tidak boleh kosong.
- Tampilkan loading indicator dan nonaktifkan tombol submit saat proses ke Firebase berlangsung.
- Tangani error jaringan / kondisi tidak ada internet agar loading tidak berjalan terus-menerus.

## 4. Warna Tema
- Primary: `#4F46E5` (Biru Indigo)
- Accent: `#10B981` (Hijau Zamrud)
- Background: `#F8F9FC` (Abu-abu Sangat Muda)
- Surface: `#FFFFFF` (Putih Bersih)
- Text: `#1F2937` (Charcoal)

Definisikan tema secara terpusat di `main.dart` dan gunakan `Theme.of(context)` pada setiap halaman.

## 5. Workflow Wajib AI Agent
- **Dilarang menulis kode sebelum tahap PLAN disetujui manusia.**
- Ikuti urutan 5 tahap per fitur tanpa melompati tahap:
  1. **PLAN:** Susun analisis kebutuhan, struktur data Firestore, validasi input, dan daftar file (tanpa kode).
  2. **REVIEW:** Tunggu tinjauan dan persetujuan manusia. Jika ada revisi, perbarui rencana tanpa menulis kode.
  3. **EXECUTE:** Hanya kerjakan sesuai rencana yang disetujui dan jangan menambah fitur di luar permintaan.
  4. **TEST:** Buatkan tabel skenario *black-box testing* (kondisi normal & error) dengan kolom *Hasil Aktual* dan *Status* dikosongkan untuk diuji langsung oleh mahasiswa.
  5. **EVALUATE:** Berikan evaluasi menyeluruh berdasarkan rencana, kode, dan hasil pengujian tanpa mengubah kode terlebih dahulu.
- Kode harus bersih, diberi komentar seperlunya, dan mudah dijelaskan saat demo.