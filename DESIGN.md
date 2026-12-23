# DESIGN — Rescue the Pet

Catatan desain: kenapa game ini dibuat begini, dan apa yang dikerjakan di Phase 2.

---

## 1. Rumus yang dipinjam dari Steal an Egg

Steal an Egg bukan viral karena "mencuri". Ia viral karena empat hal ini bersamaan:

| Elemen | Steal an Egg | Rescue the Pet |
|---|---|---|
| **Verb 1 kata** | Steal | Rescue |
| **Objek lucu & konkret** | Telur | Anjing, kucing, kelinci |
| **Risiko sosial** | Base-ku dirampok | Hewan tangkapanku bisa direbut |
| **Progresi terlihat** | Upgrade base | Upgrade klinik + rarity naik |

Yang saya ambil: **verb sederhana + objek lucu + rasa memiliki**.
Yang saya ganti: genre-nya. Bukan "mencuri dari orang", tapi **menolong** —
lalu di Phase 2 menambahkan risiko bahwa yang kamu tolong bisa dirampok.

Kombinasi "menolong + bisa dirampok" itu jauh lebih kaya secara cerita daripada
"mencuri" saja: pemain jadi punya alasan moral, dan pengkhianatannya terasa lebih
berarti saat direkam untuk TikTok.

---

## 2. Loop inti (sudah dibangun — Phase 1)

```
cari hewan terluka  →  Rescue  →  bawa ke klinik  →  sembuh  →  Cash
        ↑                                                         │
        └───────────── respawn 2 detik ◄──── upgrade ◄────────────┘
```

### Kenapa tiap keputusan dibuat begitu

**12 hewan hidup bersamaan, bukan spawn terus-menerus**
Kalau hewan terlalu banyak, tidak ada rasa kekurangan dan tidak ada perebutan.
Angka 12 di map 400×400 membuat pemain selalu melihat 2–3 kandidat dan harus
memilih — di situlah muncul "eh yang itu lebih langka!".

**Bawa maksimal 1 di awal**
Slot bawa adalah sumber ketegangan. Kalau bisa bawa 20 sekaligus, tidak ada
alasan untuk berhati-hati, dan tidak ada gunanya upgrade Slot Bawa.

**Harus ke klinik milik sendiri**
Ini yang menanam rasa memiliki. Klinik ditandai warna + namamu di papan.
Tanpa ini, map cuma tempat farming tanpa identitas.

**Hewan jatuh saat mati, bukan hilang**
Kalau hilang, pemain merasa dihukum dan akan frustrasi. Kalau jatuh di tempat,
pemain lain bisa memungutnya — itu persis momen kekacauan yang direkam orang.

**Server memegang semua angka**
Klien tidak pernah mengirim "tambah 1000 cash". Klien hanya bilang "saya mau
ambil hewan ini", lalu server memvalidasi jarak. Ini standar wajib kalau game
mau dipublish — kalau tidak, cheater langsung menghancurkan ekonomi di hari pertama.

---

## 3. Ekonomi

### Rarity sekarang

| Rarity | Peluang | Payout | Warna |
|---|---|---|---|
| Common | 50% | 10 | abu |
| Uncommon | 25% | 25 | hijau |
| Rare | 13% | 60 | biru |
| Epic | 7% | 150 | ungu |
| Legendary | 3.5% | 400 | oranye |
| Mythic | 1.5% | 1000 | merah muda |

Rasio Common:Mythic = **50:1,5 ≈ 33:1**. Artinya rata-rata pemain melihat
Mythic sekali tiap ±400 hewan. Cukup jarang untuk jadi momen, cukup sering
untuk tidak pernah terasa mustahil.

### Upgrade sekarang

| Upgrade | Harga awal | Pengali | Efek |
|---|---|---|---|
| Kecepatan Sembuh | 50 | ×1,6/tiap level | 3s → 0,57s di level 10 |
| Bonus Uang | 75 | ×1,7/tiap level | +15% per level, +150% di level 10 |
| Slot Bawa | 250 | ×3,0/tiap level | 1 → 4 slot |

**Masalah yang saya sadari dan perlu kamu putuskan:**

Harga pakai eksponen, tapi tidak ada sumber Cash yang naik eksponensial.
Artinya pemain akan **macet** di sekitar level 5–6 tiap upgrade, dan tidak ada
alasan untuk terus bermain. Ini adalah kelemahan terbesar Phase 1.

**Sudah dikerjakan:** zona spawn bertingkat (`Config.Tiers` di `Config.luau`).
Common hanya muncul di Zona Aman dekat spawn; Mythic hanya di Zona Berbahaya
di pinggir map. Tiap titik spawn diberi warna neon (hijau/kuning/merah) supaya
pemain membaca risiko tanpa perlu teks. Payout kini naik seiring pemain berani
menjelajah, dan harga eksponen punya pasangan yang sepadan.

Kalau setelah diuji pemain masih terasa macet, naikkan `MaxRadius` Zona
Berbahaya atau kurangi bobot Common di `Pool`-nya.

---

## 4. Phase 2 — Mekanik Mencuri (inti viralitas)

> **Ini fitur dengan nilai paling tinggi.**

**Status saat ini:**

| Sub-bagian | Status |
|---|---|
| 4.1 Rampas dari bahu + stun | ✅ Sudah jalan |
| 4.4 Anti-griefing | ✅ Sudah jalan |
| 4.2 Rampas dari klinik | ⬜ Belum |
| 4.3 Pencegahan (tembok, alarm) | ⬜ Belum |

### 4.1 Rampas dari bahu
Saat pemain A membawa hewan, pemain B dalam jarak 8 stud bisa menekan
**Snatch**. Efeknya:
- Hewan pindah ke B
- A terkena **stun 1,2 detik** (animasi kaget + terdorong)
- Cooldown 5 detik untuk B

**Kenapa stun penting:** tanpa stun, rampasan terasa murah dan korban tidak
punya kesempatan. Dengan stun, korban *melihat* pencurinya kabur — dan di situlah
pemain berteriak di voice chat. Momen itu yang direkam.

### 4.2 Rampas dari klinik
Zona klinik menjadi **terbuka** selama 3 detik pertama setelah pemain masuk area.
Pemain lain bisa masuk dan mencuri hewan yang sedang disembuhkan.

Ini menciptakan *timing play*: cepat sampai = aman, lambat = kehilangan.

### 4.3 Pencegahan
Untuk menyeimbangkan agar tidak bikin benci:
- Pagar klinik bisa ditutup dengan upgrade **Tembok** (mahal, terbatas)
- Ada **alarm** yang memberi tahu pemilik saat kliniknya diserang
- Pencuri hanya bisa membawa **1** hewan per rampasan

### 4.4 Anti-griefing
- Pemain baru (umur akun < 7 hari) **tidak bisa dirampas** — lindungi pendatang
- Maksimal 3 rampasan per menit per pelaku
- Ada tombol **Report** sederhana

---

## 5. Phase 2 — Lapisan sosial

### 5.1 Peringkat & pengumuman
**Sudah jalan:** `leaderstats` (Cash + Hewan) tampil otomatis di menu pemain
Roblox, dan pengumuman server saat seseorang menemukan Legendary/Mythic.
Belum ada: pengumuman saat upgrade terakhir diselesaikan.

### 5.2 Trading
Pemain bisa menukar hewan sebelum disembuhkan. Butuh:
- UI pilih hewan + konfirmasi dua arah
- Validasi server ketat (mencegah item duplikat)

### 5.3 Daily reward
**Sudah jalan.** Hari pertama masuk tiap hari memberi `Config.DailyReward`
(200 Cash), disimpan lewat field `LastDaily` di DataStore.

Belum ada: pet langka eksklusif sebagai hadiah hari ke-7 — ini yang paling
kuat untuk memaksa pemain kembali besok.

### 5.4 Pet langka eksklusif
Hewan yang hanya bisa didapat dari event/season. Inilah yang membuat orang
memamerkan koleksinya — dan alasan mereka tetap bermain setelah bosan.

---

## 6. Monetisasi (setelah game stabil)

| Produk | Harga | Nilai jujurnya |
|---|---|---|
| **2× Cash permanen** | 199 Robux | Konvensi standar, diterima pemain |
| **Slot Bawa +1** | 149 Robux | Mempercepat progresi, bukan menang |
| **Tembok Klinik** | 99 Robux | Pertahanan — hati-hati, ini bisa jadi pay-to-win |
| **Trail / efek Rescue** | 75 Robux | Kosmetik murni, paling aman |

**Prinsip:** jual **kecepatan dan gaya**, jual **bukan kemenangan**.
Kalau pemain free-to-play bisa kalah karena yang bayar lebih kuat, game ini
akan mati di komentar dan rating-nya anjlok.

---

## 7. Optimasi mobile (wajib — mayoritas pemain Roblox di HP)

Sudah dikerjakan di Phase 1:
- Tombol **Rescue** pakai ProximityPrompt bawaan → otomatis jadi tombol layar sentuh
- Layout UI menyesuaikan ukuran layar (`applyLayout`)
- Panel bawah digeser agar tidak tertimpa tombol TOKO
- Semua Part dibangun dari primitif → draw call rendah

Belum dikerjakan:
- **StreamingEnabled** — agar map tidak dimuat sekaligus di HP kentang
- Batasi jumlah Part: sekarang ±180 part. Aman, tapi jangan naikkan drastis
- Uji di perangkat beneran, bukan cuma emulator

---

## 8. Kenapa game ini bisa gagal — baca jujur

Saya harus tulis ini supaya ekspektasimu realistis:

1. **Loop inti saja tidak cukup.** Banyak game serupa mati di 50 pengunjung.
   Yang membedakan adalah mekanik mencuri + momen sosial.
2. **Tanpa rekaman TikTok, tidak ada yang datang.** Kamu perlu aktif mempromosikan.
3. **Keseimbangan salah = keluhan.** Kalau mencuri terasa terlalu kejam, rating anjlok.
4. **Update berkala.** Roblox butuh alasan untuk pemain kembali.

Estimasi jujur: Phase 1 yang sekarang = **mainan yang jalan**, bukan game viral.
Viralitas muncul di Phase 2, dan itupun tidak dijamin — tergantung eksekusi dan promosi.

---

## 9. Urutan pengerjaan yang disarankan

| # | Tugas | Status |
|---|---|---|
| 1 | Tes sampai tanpa error | ⬜ **Menunggu kamu** |
| 2 | Sumber Cash bertingkat (zona spawn) | ✅ |
| 3 | Mekanik rampas dari bahu | ✅ |
| 4 | Stun + feedback kuat | ✅ |
| 5 | Leaderstats + pengumuman | ✅ |
| 6 | Daily reward | ✅ |
| 7 | Rampas dari klinik + tembok | ⬜ Belum |
| 8 | Optimasi mobile menyeluruh | ⬜ Belum |
| 9 | Publish + ikon + thumbnail | ⬜ Belum |
| 10 | Game Pass | ⬜ Belum |

**Jangan promosikan sebelum nomor 8 selesai.** Nomor 1–6 sudah dikerjakan,
jadi game ini sekarang sudah punya loop inti *dan* lapisan sosialnya. Tapi
pemain yang datang lalu langsung lag di HP tidak akan kembali, dan Roblox
mencatat angka itu untuk menentukan apakah game-mu direkomendasikan.

**Langkah berikutnya yang paling penting: nomor 1.** Semua kode sudah lolos
analisis statis, tapi belum pernah dijalankan sekali pun. Error yang muncul
waktu pertama kali ditekan Play tidak akan ketahuan sampai kamu mencobanya.

---

## 10. Berkas di proyek ini

```
rescue-the-pet/
├── PANDUAN.md          ← mulai dari sini
├── DESIGN.md           ← dokumen ini
└── src/
    ├── Config.luau     ← tuning: rarity, harga, ukuran peta
    ├── GameServer.luau ← seluruh logika sisi server
    └── HUDClient.luau  ← seluruh tampilan layar
```

Semua dihasilkan dari kode — peta, pohon, klinik, hewan.
Tidak ada aset unduhan, tidak ada yang perlu digambar di Studio.
