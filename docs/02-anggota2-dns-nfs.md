# Anggota 2 — DNS (BIND9) & File Sharing (NFSv4) · Host `srv1`

**Nama:** ____________  **Buddy:** Anggota 3 (Web)
**VM:** `srv1-infra` · 192.168.56.11 · **host: laptop kamu** · **Rubrik utama:** K2

DNS adalah fondasi: semua anggota lain menunggu DNS untuk memakai nama `kel03.lab`. **Targetkan DNS selesai di pekan 13.** Sebagai host, laptopmu harus online sesuai `docs/jadwal-host.md`, sebab srv1 mati berarti DNS dan NFS seluruh tim ikut mati.

## Tujuan Akhir (hari presentasi)

- `dig portal.kel03.lab @192.168.56.11` menjawab benar; reverse lookup (`dig -x`) juga benar; node lain me-resolve nama lewat DNS yang didorong ZeroTier.
- Hanya subnet lab yang boleh query/recursion.
- NFSv4 aktif, share dibatasi hanya untuk srv2, ter-mount otomatis di srv2.
- Demo: tulis ke share `rw` berhasil, tulis ke share `ro` ditolak.

```mermaid
flowchart LR
    C["Node lab<br/>srv2, srv3, laptop"] -- "DNS 53<br/>kel03.lab" --> B["srv1 BIND9<br/>zona forward + reverse"]
    B -- "nama lain" --> FW["Forwarder<br/>1.1.1.1 / 8.8.8.8 via NAT"]
    S2["srv2 NFS client"] -- "NFSv4 2049<br/>hanya IP .12" --> N["srv1 nfs-kernel-server<br/>/srv/nfs/materi ro<br/>/srv/nfs/tugas rw"]
```

## Tugas per Pekan

### Pekan 13

- [ ] Buat VM `srv1-infra` dari ISO (NAT saja, jalur darurat `127.0.0.1:2222`) dan jalankan `bootstrap/` (panduan di dokumen A1). Minta A1 mengotorisasi node dan memberi IP `.11`.
- [ ] Isi jadwal online laptopmu di `docs/jadwal-host.md`; atur laptop agar tidak sleep saat VM berjalan.
- [ ] Instal dan konfigurasi BIND9, zona forward + reverse (lihat panduan).
- [ ] Minta A1 mengaktifkan DNS di ZeroTier Central (`kel03.lab` → `192.168.56.11`); verifikasi dari srv2/srv3/laptop.
- [ ] Umumkan DNS siap di chat; komit file ke `dns/`.

### Pekan 14

- [ ] Instal `nfs-kernel-server`, buat direktori share, atur izin, `exports` per host.
- [ ] Nonaktifkan NFSv3 (hanya v4 → cukup port 2049).
- [ ] Atur mount di srv2 (`/mnt/materi`, `/mnt/tugas`) lewat PR yang direview A3.
- [ ] Beri A5 daftar port (53 tcp/udp, 2049 tcp). Beri A4 daftar path yang perlu di-backup.
- [ ] Tulis `docs/runbook-dns.md` dan `docs/runbook-nfs.md`.

### Pekan 15

- [ ] Uji kegagalan: matikan BIND9 → apa dampaknya ke web, Prometheus, backup? Catat.
- [ ] Uji kinerja NFS lewat ZeroTier (`zerotier-cli peers` harus `DIRECT`). Catat bila lambat.
- [ ] (Bonus) DNS sekunder di srv3 (`type secondary`, zone transfer terbatas).
- [ ] Latihan demo bagianmu (2 menit).

## Panduan Teknis — DNS

```bash
sudo apt install -y bind9 bind9-utils bind9-dnsutils
sudo mkdir -p /etc/bind/zones
```

`/etc/bind/named.conf.options`:

```
options {
    directory "/var/cache/bind";
    listen-on { any; };            # interface zt... baru muncul setelah boot; batasi lewat ACL + UFW
    listen-on-v6 { none; };
    allow-query     { 127.0.0.1; 192.168.56.0/24; };
    allow-recursion { 127.0.0.1; 192.168.56.0/24; };
    allow-transfer  { none; };
    forwarders { 1.1.1.1; 8.8.8.8; };
    dnssec-validation auto;
    version "none";
};
```

`/etc/bind/named.conf.local`:

```
zone "kel03.lab" {
    type primary;
    file "/etc/bind/zones/db.kel03.lab";
};
zone "56.168.192.in-addr.arpa" {
    type primary;
    file "/etc/bind/zones/db.192.168.56";
};
```

`/etc/bind/zones/db.kel03.lab`:

```
$TTL 3600
@   IN SOA ns1.kel03.lab. admin.kel03.lab. (
        2026112201 ; serial (YYYYMMDDnn, naikkan tiap edit!)
        3600 900 604800 300 )
@       IN NS  ns1.kel03.lab.
ns1     IN A   192.168.56.11
srv1    IN A   192.168.56.11
file    IN A   192.168.56.11
srv2    IN A   192.168.56.12
www     IN A   192.168.56.12
portal  IN A   192.168.56.12
db      IN A   192.168.56.12
srv3    IN A   192.168.56.13
mon     IN A   192.168.56.13
backup  IN A   192.168.56.13
grafana IN CNAME mon
```

`/etc/bind/zones/db.192.168.56`:

```
$TTL 3600
@   IN SOA ns1.kel03.lab. admin.kel03.lab. ( 2026112201 3600 900 604800 300 )
@   IN NS  ns1.kel03.lab.
11  IN PTR srv1.kel03.lab.
12  IN PTR srv2.kel03.lab.
13  IN PTR srv3.kel03.lab.
```

Validasi dan jalankan:

```bash
sudo named-checkconf
sudo named-checkzone kel03.lab /etc/bind/zones/db.kel03.lab
sudo named-checkzone 56.168.192.in-addr.arpa /etc/bind/zones/db.192.168.56
sudo systemctl restart named && sudo systemctl enable named
sudo ss -lntup | grep ':53'
dig @192.168.56.11 portal.kel03.lab +short
dig @192.168.56.11 -x 192.168.56.12 +short
dig @192.168.56.11 example.com +short      # tes forwarder/rekursi
```

Dari node lain (setelah `allowDNS=1`): `resolvectl status` harus menampilkan DNS `192.168.56.11` pada interface `zt…` dan `dig portal.kel03.lab +short` (tanpa `@`) berhasil.

> **Fallback** jika DNS dorongan ZeroTier tidak bekerja di satu node: `sudo resolvectl dns <iface-zt> 192.168.56.11 && sudo resolvectl domain <iface-zt> kel03.lab` (tidak permanen), atau tambah entri sementara di `/etc/hosts`. Laporkan ke A1.

## Panduan Teknis — NFSv4

```bash
sudo apt install -y nfs-kernel-server
sudo groupadd -g 2001 dosen          # GID harus SAMA di srv1 dan srv2
sudo mkdir -p /srv/nfs/{materi,tugas}
sudo chown root:dosen /srv/nfs/materi && sudo chmod 2775 /srv/nfs/materi
sudo chown root:dosen /srv/nfs/tugas  && sudo chmod 2775 /srv/nfs/tugas
```

Nonaktifkan NFSv3 di `/etc/nfs.conf`, bagian `[nfsd]`: `vers3=n`, `vers4=y`. Lalu `exports`:

```
# /etc/exports  (IP ZeroTier srv2)
/srv/nfs/materi 192.168.56.12(ro,sync,no_subtree_check,root_squash)
/srv/nfs/tugas  192.168.56.12(rw,sync,no_subtree_check,root_squash)
```

```bash
sudo exportfs -rav && sudo exportfs -v
sudo systemctl restart nfs-server && sudo systemctl enable nfs-server
```

Di **srv2** (koordinasi dengan A3 lewat PR):

```bash
sudo apt install -y nfs-common
sudo mkdir -p /mnt/materi /mnt/tugas
# /etc/fstab  (automount: baru mount saat diakses, jadi ZeroTier + DNS sudah siap)
file.kel03.lab:/srv/nfs/materi /mnt/materi nfs4 ro,_netdev,nofail,x-systemd.automount,x-systemd.mount-timeout=10 0 0
file.kel03.lab:/srv/nfs/tugas  /mnt/tugas  nfs4 rw,_netdev,nofail,x-systemd.automount,x-systemd.mount-timeout=10 0 0
sudo systemctl daemon-reload && sudo mount -a
mount | grep nfs ; nfsstat -m
```

Tes: `touch /mnt/tugas/tes.txt` (berhasil) vs `touch /mnt/materi/tes.txt` (ditolak, *read-only*). Dari node lain (mis. srv3) mount harus **ditolak** karena tidak ada di `exports`.

> UID/GID numerik harus sama di server dan klien — jika tidak, izin file terlihat "salah". Buat user/grup dengan ID identik.

## Yang Kamu Terima / Serahkan

| Dari/Ke | Isi |
|---|---|
| ◄ A1 | Otorisasi node + IP `.11`, DNS didorong ZeroTier |
| ➜ semua | Zona DNS final & DNS aktif (**akhir pekan 13**) |
| ➜ A3 | Share NFS siap di-mount; GID `dosen` |
| ➜ A4 | Path backup: `/etc/bind`, `/srv/nfs`, `/etc/exports` |
| ➜ A5 | Port: 53 tcp/udp (subnet), 2049 tcp (srv2), 22 |

## Bukti untuk Demo & Dokumentasi

- Output `dig` forward + reverse; `named-checkzone`; `ss -lntup`.
- `exportfs -v`, `mount | grep nfs`, uji `rw` vs `ro`, penolakan dari host tidak berizin.
- Runbook: instal, tambah rekaman (naikkan serial), restart, troubleshooting, **cara bangun ulang srv1 di laptop lain** (bootstrap → ZeroTier → restore config).

## Pertanyaan yang Mungkin Muncul

- Apa beda DNS autoritatif dan rekursif? Mengapa `allow-recursion` dibatasi?
- Fungsi SOA serial, NS, PTR, CNAME? Apa yang terjadi jika serial tidak dinaikkan?
- Bagaimana node lain tahu server DNS-nya? (dorongan DNS ZeroTier / `allowDNS`) Mengapa `listen-on any`?
- NFSv3 vs NFSv4: port, keamanan? Apa itu `root_squash`? Mengapa export dibatasi per host?
- Apa yang terjadi pada web jika NFS atau DNS mati? (`nofail`, automount)

## Jebakan Umum

- Lupa titik di akhir nama (`ns1.kel03.lab.`) di file zona → nama ditambah dua kali.
- Edit zona tanpa menaikkan serial.
- `listen-on` ke IP ZeroTier → BIND gagal mendengarkan karena interface belum ada saat boot.
- Laptop host sleep → seluruh tim kehilangan DNS.
- `allowDNS` belum aktif di node tertentu.
- GID/UID berbeda antara srv1 dan srv2.
