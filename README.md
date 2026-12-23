# 🐾 Rescue the Pet

Game Roblox bertema penyelamatan hewan. Loop intinya sederhana dan bisa dipahami
dalam 15 detik: **cari hewan terluka → Rescue → bawa ke klinik → sembuh → dapat Cash.**

Yang membedakannya dari game sejenis: **hewan yang sedang kamu bawa bisa dirampas
pemain lain.** Menolong sekaligus menghadapi risiko — di situlah cerita pemain
dan momen konten untuk TikTok muncul.

---

## Mulai di sini

👉 **[PANDUAN.md](./PANDUAN.md)** — panduan langkah-demi-langkah untuk orang yang
belum pernah membuka Roblox Studio. Instalasi, penempelan script, tes pertama,
dan cara membaca error.

👉 **[DESIGN.md](./DESIGN.md)** — catatan desain: kenapa tiap keputusan dibuat
begitu, analisis kenapa Steal an Egg bisa viral, kelemahan ekonomi yang sudah
diperbaiki, dan rencana Phase 2 yang belum dikerjakan.

---

## Fitur yang sudah jalan

| Fitur | Detail |
|---|---|
| Loop inti | Cari → Rescue → bawa → sembuh → Cash |
| 3 spesies | Anjing, kucing, kelinci — dibangun dari Part, tanpa aset unduhan |
| 6 rarity | Common sampai Mythic, pengumuman server saat dapat yang langka |
| **3 zona spawn** | Hijau/kuning/merah — makin jauh, makin langka dan mahal |
| **Mekanik rampas** | Rebut hewan dari bahu pemain lain, korban terdiam 1,2 detik |
| **Anti-griefing** | Cooldown 5 detik, maks 3/menit, akun < 7 hari kebal |
| **Peringatan bahaya** | Panel bawah memerah kalau ada pemain mendekat saat kamu membawa |
| 4 klinik | Tiap pemain punya klinik sendiri, ditandai warna + nama |
| 3 upgrade | Kecepatan sembuh, bonus uang, slot bawa |
| **Leaderboard** | Cash + jumlah hewan, tampil otomatis di menu pemain Roblox |
| **Reward harian** | +200 Cash tiap hari pertama login |
| Penyimpanan data | DataStore dengan autosave + simpan saat server tutup |
| Anti-cheat | Semua validasi di server — klien tidak pernah mengirim angka |
| Mobile | Layout menyesuaikan layar, tombol bawaan Roblox untuk layar sentuh |

---

## Struktur

```
src/
├── Config.luau      ← semua angka tuning: rarity, harga, zona, konstanta rampas
├── GameServer.luau  ← peta, hewan, bawa, klinik, rampas, uang, DataStore
└── HUDClient.luau   ← cash, indikator bawa, bil sembuh, toko, tombol rampas
```

Semua elemen dunia **dibangun dari kode** — peta, pohon, klinik, hewan.
Tidak ada file aset, tidak ada yang perlu digambar di Studio.

---

## Instalasi singkat

1. Instal **Roblox Studio** gratis dari <https://www.roblox.com/create>
2. Buat place baru dari template **Baseplate**
3. Aktifkan **Game Settings → Security → Enable Studio Access to API Services**
4. Buat 3 objek lalu tempel isi tiap file (detail lengkap di [PANDUAN.md](./PANDUAN.md)):

| File | Jenis objek | Letak |
|---|---|---|
| `Config.luau` | **ModuleScript** | `ReplicatedStorage` |
| `GameServer.luau` | **Script** | `ServerScriptService` |
| `HUDClient.luau` | **LocalScript** | `StarterPlayer > StarterPlayerScripts` |

5. Tekan **Play** (F5)

---

## Status proyek

Loop inti dan lapisan sosial sudah selesai. Yang belum dikerjakan, urut sesuai
nilai: rampas dari klinik, tembok pertahanan, optimasi mobile menyeluruh,
publish + ikon, lalu Game Pass. Rinciannya di [DESIGN.md](./DESIGN.md) bagian 9.

**Kode ini belum pernah dijalankan sekali pun.** Sudah lolos analisis statis
Luau, tapi belum diuji di Roblox Studio — error pertama baru akan terlihat
waktu kamu menekan Play.

---

## Lisensi

Bebas dipakai dan dimodifikasi untuk proyekmu sendiri.
