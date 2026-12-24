# PANDUAN — Rescue the Pet

Panduan ini ditulis untuk orang yang **belum pernah membuka Roblox Studio**.
Ikuti urutannya. Kalau ada yang tidak cocok dengan tampilanmu, berhenti dan kirim
screenshot ke saya.

---

## BAGIAN 1 — Siapkan Roblox Studio (sekali saja)

### 1.1 Buat akun Roblox
1. Buka **https://www.roblox.com** → klik **Sign Up**
2. Isi tanggal lahir, username, password
3. Selesai. Catat username-nya.

### 1.2 Unduh Roblox Studio
1. Buka **https://www.roblox.com/create**
2. Klik tombol **Start Creating** atau **Download Studio**
3. Jalankan file yang terunduh, ikuti proses instalasi
4. Buka **Roblox Studio**, login pakai akun tadi

> Studio ini **gratis**. Tidak ada biaya apa pun.

### 1.3 Buat proyek baru
1. Di layar awal Studio, pilih template **Baseplate**
2. Kamu akan masuk ke editor dengan satu kotak abu-abu di tengah

### 1.4 Buka dua panel penting
Di menu atas, klik **View**:
- centang **Explorer** (daftar isi game — di kanan)
- centang **Output** (tempat error muncul — di bawah)

> **Output wajib terbuka.** Semua pesan error akan muncul di situ.

---

## BAGIAN 2 — Aktifkan penyimpanan data

Uang dan level pemain disimpan lewat fitur bernama DataStore. Fitur ini **dimatikan
secara default** dan harus dinyalakan.

1. Klik menu **Home** di atas
2. Klik **Game Settings**
3. Pilih tab **Security**
4. Nyalakan **Enable Studio Access to API Services**
5. Klik **Save**

> Jika tombol Game Settings abu-abu / tidak bisa diklik:
> **File → Publish to Roblox As...** dulu, baru ulangi langkah di atas.
>
> Kalau fitur ini tidak dinyalakan, game **tetap jalan** — hanya uang tidak
> tersimpan. Akan muncul peringatan kuning di Output.

---

## BAGIAN 3 — Tempel ketiga script

Kamu akan membuat **3 objek baru** lalu menempel kode dari file yang sudah saya tulis.

File kodenya ada di folder ini:

```
rescue-the-pet/
└── src/
    ├── Config.luau        → ReplicatedStorage
    ├── GameServer.luau    → ServerScriptService
    └── HUDClient.luau     → StarterPlayerScripts
```

Buka file `.luau` dengan **Notepad** (Windows) atau **Text Editor** (Linux).
Tekan **Ctrl+A** lalu **Ctrl+C** untuk menyalin seluruh isinya.

---

### 2.1 Buat `Config`

1. Di panel **Explorer**, cari **ReplicatedStorage**
2. **Klik kanan** ReplicatedStorage → **Insert Object** → pilih **ModuleScript**
3. Objek baru muncul dengan isi bawaan `return {}`
4. **Klik kanan** objek itu → **Rename** → ketik `Config` → Enter
5. **Klik dua kali** `Config` untuk membukanya di jendela editor
6. **Hapus semua isi bawaannya**
7. **Ctrl+V** tempel isi `Config.luau`
8. **Ctrl+S** untuk simpan

---

### 2.2 Buat `GameServer`

1. Di **Explorer**, cari **ServerScriptService**
2. **Klik kanan** → **Insert Object** → pilih **Script** (bukan LocalScript!)
3. **Rename** jadi `GameServer`
4. Buka, hapus isi bawaan, tempel isi `GameServer.luau`
5. **Ctrl+S**

---

### 2.3 Buat `HUDClient`

1. Di **Explorer**, cari **StarterPlayer**
2. **Klik panah** di sebelahnya untuk membuka → akan muncul **StarterPlayerScripts**
3. **Klik kanan StarterPlayerScripts** → **Insert Object** → pilih **LocalScript**
4. **Rename** jadi `HUDClient`
5. Buka, hapus isi bawaan, tempel isi `HUDClient.luau`
6. **Ctrl+S**

---

### 2.4 Hasil akhir di Explorer

Harus terlihat seperti ini:

```
ReplicatedStorage
   Config            (ModuleScript)

ServerScriptService
   GameServer        (Script)

StarterPlayer
   StarterPlayerScripts
      HUDClient      (LocalScript)

Workspace
   Baseplate
```

> **Kesalahan paling umum:** salah pilih jenis objek.
> - `Config` → **ModuleScript**
> - `GameServer` → **Script**
> - `HUDClient` → **LocalScript**
>
> Kalau salah, klik kanan objek → **Delete**, lalu ulangi.

> **Soal Baseplate:** setelah game jalan, Baseplate abu-abu bawaan template
> dihapus otomatis oleh `GameServer` dan diganti tanah rumput.
> Kamu tidak perlu menghapusnya manual.

---

## BAGIAN 4 — Tes pertama

1. Tekan tombol **Play** ▶ di bagian atas (atau **F5**)
2. Tunggu beberapa detik

**Yang harus muncul:**
- Peta rumput dengan **5 biome** berwarna berbeda (hijau di tengah, tanah merah di pinggir)
- Pohon dan batu yang menyebar sesuai biome
- 4 bangunan klinik berwarna berbeda
- **Kios TOKO** berwarna emas di dekat titik spawn
- **Papan nama zona** di batas tiap biome
- Hewan-hewan kecil berdiri di map, dengan label warna di atasnya
- Kotak **Cash** di kanan atas
- **Chip nama zona** di atas layar (contoh: TAMAN PUSAT)
- Panel **Membawa 0/1** di bawah tengah
- Tombol **TOKO** di kanan bawah
- Jendela **Cara Main** yang menghilang sendiri setelah 25 detik

**Di Output harus tertulis:**
```
[PetRescue] Server siap. 12 hewan di map.
```

### Biome dan zona spawn — sumber uang utama

Peta dibagi jadi 5 cincin biome. Tanah, pohon, dan isinya berubah tiap biome,
dan **makin jauh dari tengah, makin langka hewannya**:

| Biome | Jarak | Hewan yang muncul | Risiko |
|---|---|---|---|
| 🟢 Taman Pusat | 0–45 | — (spawn & kios) | aman |
| 🟢 Padang Rumput | 45–78 | Common, Uncommon | aman |
| 🟡 Hutan Lebat | 78–106 | + Rare, Epic | penjaga + rampas |
| 🔴 Tebing Bahaya | 106–130 | + Legendary, Mythic | penjaga + rampas |
| 🔵 Lembah Klinik | 130–200 | — (lokasi klinik) | aman |

Kalau kamu cuma muter di tengah, uangmu akan macet. Hadiah besar ada di
Hutan dan Tebing — tapi di situ juga ada penjaga dan pemain lain.

### Bobot hewan — mekanik khas game ini
Hewan yang lebih langka **lebih berat**, jadi kamu jalan lebih lambat saat
membawanya:

| Rarity | Bobot | Kecepatan jalan |
|---|---|---|
| Common | 5 kg | 15 |
| Uncommon | 10 kg | 14 |
| Rare | 16 kg | 12,8 |
| Epic | 24 kg | 11,2 |
| Legendary | 34 kg | 9,2 |
| Mythic | 48 kg | 8 (paling lambat) |

Angka kecepatan tampil di panel bawah saat kamu membawa hewan.
Kecepatan normal tanpa beban adalah **16**.

### Penjaga zona
Di Hutan dan Tebing ada **NPC penjaga melayang** bertanda "PENJAGA":

- Dia mengabaikan pemain yang tidak membawa hewan
- Begitu kamu masuk zonanya sambil membawa hewan, dia **mengejar**
- Kalau ketangkap: hewanmu direbut, dikembalikan ke sarangnya, dan kamu kena stun
- **Dia tidak bisa keluar dari zonanya** — begitu kamu melewati batas, kamu aman
- Kecepatannya 13,5: hewan Common/Uncommon masih bisa kamu loloskan,
  Rare ke atas hampir pasti ketangkap

### Cara bermain
1. Berjalan ke hewan (WASD, atau thumbstick di HP)
2. Dekati sampai muncul tombol **Rescue** → tekan **E** (atau tombol di layar)
3. Hewan naik ke bahumu
4. Cari klinik yang **namamu tertulis di papan namanya**
5. Masuk ke lantai hijau menyala di dalam klinik
6. Bil sembuh berjalan → **+Cash** muncul
7. Buka **TOKO** — lewat kios emas di dekat spawn, atau tombol TOKO di kanan bawah

### Mekanik rampas
- Kalau ada pemain lain **sedang membawa hewan** di dekatmu, tombol merah **RAMPAS** muncul di bawah
- Tekan untuk mengambil hewan mereka — mereka terdiam 1,2 detik dan bisa kamu kabur
- Cooldown 5 detik per rampasan, maksimal 3 per menit
- **Akun di bawah 7 hari tidak bisa dirampas** — kamu aman selama masa awal
- Kalau kamu sedang membawa dan ada pemain mendekat, teks di panel bawah berubah merah: **AWAS!**

### Reward harian
Login pertama tiap hari memberi **+200 Cash** otomatis, langsung terhitung
saat kamu masuk.

### Berhenti
Tekan **Esc** → **Stop** (atau tombol Stop ■)

---

## BAGIAN 5 — Kalau ada error

### Langkah 1: baca Output
Panel **Output** di bawah akan menampilkan teks merah. Formatnya:
```
GameServer.luau:123: pesan error
```

### Langkah 2: kirim ke saya
Salin **seluruh teks merah** itu dan kirim. Sertakan juga:
- Script mana (`Config` / `GameServer` / `HUDClient`)
- Apa yang kamu lakukan sebelum error muncul

### Masalah yang sudah saya antisipasi

| Gejala | Penyebab | Solusi |
|---|---|---|
| Output kuning: `Gagal load data` | DataStore belum diaktifkan | Ulangi Bagian 2 |
| Tidak ada hewan di map | Script belum jalan | Cek `GameServer` ada di ServerScriptService, jenis **Script** |
| Tombol Rescue tidak muncul | Terlalu jauh | Dekati hewan, jarak maksimal 12 stud |
| Uang tidak bertambah | Belum masuk zona klinik | Pastikan klinik **milikmu** (namamu di papan), bukan milik orang lain |
| Tanah masih abu-abu | Baseplate template belum terhapus | Biarkan, `GameServer` menghapusnya otomatis saat Play |
| Toko tidak bisa di-scroll | Versi lama panel toko | Pastikan `HUDClient` sudah ditempel ulang (panel kini ScrollingFrame) |
| Kios tidak membuka toko | Terlalu jauh | Dekati kios emas, tekan **E** pada prompt "Buka Toko" |
| Penjaga tidak muncul | Fitur dimatikan | Cek `Config.Guardians.Enabled = true` |
| Layar hitam, tidak bisa gerak | Script error saat start | Baca teks merah di Output |
| UI tidak muncul | `HUDClient` salah jenis | Harus **LocalScript**, bukan Script |

### Reset data saat testing
Di **Explorer → ServerStorage** tidak ada datanya. Untuk menghapus simpanan:
**File → Open from File** lalu buka place baru, atau ganti nama DataStore di
`Config.luau` (`Config.DataStoreName = "PetRescue_v1_test"`).

---

## BAGIAN 6 — Tes dengan 2 pemain (opsional)

Untuk menguji apakah beberapa pemain bisa main bersama:

1. Klik tab **Test** di atas
2. Di bagian **Players**, isi **2**
3. Klik **Start**

Studio akan membuka dua jendela. Uji:
- Dua pemain punya klinik masing-masing
- Hewan yang dibawa pemain A bisa dirampas pemain B lewat tombol **RAMPAS**
- Uang terpisah per pemain

---

## Setelah game jalan

Kalau loop inti sudah bisa dimainkan tanpa error, lapor ke saya. Yang sudah
dikerjakan (cek `DESIGN.md`): mekanik rampas, biome, bobot hewan,
penjaga zona, kios toko, papan peringkat, dan daily reward.

Yang **belum** dikerjakan, urut sesuai nilai:

- Mencuri hewan langsung dari klinik orang lain
- Tembok pertahanan & mode bertahan
- Game Pass untuk monetisasi
