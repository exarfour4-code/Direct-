# DIRECT

Repository khusus untuk source aplikasi chat DIRECT.

## Build APK Android

Workflow GitHub Actions tersedia di `.github/workflows/build-direct.yml`.

### Langkah sekali saja
1. Unduh arsip source `DIRECT_v0.1_flutter_source.zip` dari percakapan ChatGPT.
2. Di halaman repository ini, pilih **Add file → Upload files**.
3. Unggah file ZIP tersebut ke folder paling atas repository (root), lalu commit ke branch `main`.
4. Buka tab **Actions** dan tunggu workflow **Build DIRECT Android APK** selesai.
5. Jika berhasil, buka run tersebut dan unduh artifact `DIRECT-preview-debug-apk`.

APK pertama adalah **preview lokal**. Tanpa konfigurasi Firebase, aplikasi belum dapat login atau mengirim pesan sungguhan.

Jangan unggah password, token, private key, atau service-account JSON ke repository.
