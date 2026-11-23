# Anggota 6 — Monitoring & Automasi · Host `srv3`

**Nama:** ____________  **Buddy:** Anggota 4 (Database/Backup)
**VM:** `srv3-ops` · 192.168.56.13 · **host: laptop kamu** (+ agen di srv1, srv2) · **Rubrik utama:** K4

Standar minimum: **Prometheus + Grafana; alert dasar (disk > 80%, CPU > 90% berkelanjutan)** dan **playbook Ansible yang idempoten** (atau skrip shell dengan `set -euo pipefail`). Alert harus bisa *dipicu live* saat demo. Laptopmu juga menampung repositori backup (salinan ke-2), jadi jaga agar tetap online sesuai `docs/jadwal-host.md`.

## Tujuan Akhir (hari presentasi)

- Grafana menampilkan dashboard 3 server; Prometheus men-scrape semua target dengan status UP.
- Alert aktif dan **terbukti menyala** saat dipicu (CPU, disk, instance down, backup basi).
- `ansible-playbook` dijalankan dua kali: kedua kali sukses, run kedua `changed=0`.

```mermaid
flowchart LR
    subgraph T["Target lewat ZeroTier"]
        N1["srv1 node_exporter :9100"]
        N2["srv2 node_exporter :9100"]
        N3["srv3 node_exporter :9100"]
        TF["textfile: backup.prom<br/>dari skrip backup A4"]
    end
    N1 --> P["Prometheus srv3<br/>scrape 15 detik"]
    N2 --> P
    N3 --> P
    TF -.-> N1
    TF -.-> N2
    P --> R["Aturan alert<br/>/etc/prometheus/rules"]
    R --> AM["Alertmanager :9093"]
    AM --> NT["UI Alertmanager<br/>(bonus: Telegram)"]
    P --> G["Grafana :3000<br/>dashboard"]
```

## Tugas per Pekan

### Pekan 13

- [ ] Buat VM `srv3-ops` dari ISO (NAT saja, jalur darurat `127.0.0.1:2222`) dan jalankan `bootstrap/` (panduan di dokumen A1). Minta A1 otorisasi node dan IP `.13`.
- [ ] Isi jadwal online laptopmu di `docs/jadwal-host.md`; atur laptop agar tidak sleep.
- [ ] Instal `prometheus-node-exporter` di srv1, srv2, srv3 (sementara lewat skrip; nanti lewat Ansible).
- [ ] Instal Prometheus + Alertmanager di srv3; scrape 3 target.
- [ ] Cek ketersediaan paket di Ubuntu 26.04 (`apt policy prometheus grafana ansible`); catat fallback.

### Pekan 14

- [ ] Instal Grafana, tambahkan datasource Prometheus, impor dashboard node (mis. ID 1860).
- [ ] Tulis aturan alert (di bawah) dan validasi dengan `promtool`.
- [ ] Aktifkan collector `systemd` dan `textfile` pada node_exporter (kontrak dengan A4).
- [ ] Mulai kerangka Ansible: inventory + playbook `baseline.yml`, uji dulu di sandbox.
- [ ] Review semua skrip shell tim dengan `shellcheck` (A4, A5, A1) lewat komentar PR.

### Pekan 15

- [ ] Selesaikan playbook: idempoten, teruji dua kali (`changed=0` pada run kedua).
- [ ] **Uji semua alert**: picu satu per satu dan dokumentasikan hasilnya.
- [ ] Ekspor dashboard JSON ke `monitoring/dashboards/`; backup konfigurasi (koordinasi A4).
- [ ] Tulis `docs/monitoring.md` (+ "apa yang dilakukan saat alert X menyala"); latihan demo (10:30–13:30).

## Panduan Teknis — Monitoring

```bash
# srv3
sudo apt install -y prometheus prometheus-alertmanager prometheus-node-exporter
# srv1 & srv2
sudo apt install -y prometheus-node-exporter
```

`/etc/default/prometheus-node-exporter` (di semua server; cek path textfile yang berlaku di sistem):

```
ARGS="--collector.systemd --collector.textfile.directory=/var/lib/prometheus/node-exporter"
```

```bash
sudo mkdir -p /var/lib/prometheus/node-exporter
sudo systemctl restart prometheus-node-exporter
curl -s localhost:9100/metrics | grep -E 'node_systemd_unit_state|node_cpu' | head
```

`/etc/prometheus/prometheus.yml`:

```yaml
global:
  scrape_interval: 15s
  evaluation_interval: 15s
alerting:
  alertmanagers:
    - static_configs:
        - targets: ['localhost:9093']
rule_files:
  - /etc/prometheus/rules/*.yml
scrape_configs:
  - job_name: prometheus
    static_configs:
      - targets: ['localhost:9090']
  - job_name: node
    static_configs:
      - targets: ['srv1.kel03.lab:9100','srv2.kel03.lab:9100','srv3.kel03.lab:9100']
```

> Target memakai nama DNS lewat ZeroTier. Jika DNS (srv1) mati, scrape ikut gagal. Itu perilaku yang wajar untuk dicatat; bila perlu, pakai IP `192.168.56.x` sebagai cadangan.

Batasi Prometheus ke localhost: di `/etc/default/prometheus` tambahkan `--web.listen-address=127.0.0.1:9090` pada `ARGS` (buka ke anggota hanya saat demo, koordinasi A5).

`/etc/prometheus/rules/infra.yml`:

```yaml
groups:
  - name: infra
    rules:
      - alert: InstanceDown
        expr: up == 0
        for: 2m
        labels: {severity: critical}
        annotations: {summary: "{{ $labels.instance }} tidak merespons"}

      - alert: DiskUsageHigh
        expr: (1 - node_filesystem_avail_bytes{fstype!~"tmpfs|overlay|squashfs"} / node_filesystem_size_bytes{fstype!~"tmpfs|overlay|squashfs"}) * 100 > 80
        for: 5m
        labels: {severity: warning}
        annotations: {summary: "Disk {{ $labels.mountpoint }} di {{ $labels.instance }} > 80%"}

      - alert: CPUHigh
        expr: 100 - (avg by (instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 90
        for: 10m
        labels: {severity: warning}
        annotations: {summary: "CPU {{ $labels.instance }} > 90% selama 10 menit"}

      - alert: MemoryHigh
        expr: (1 - node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes) * 100 > 90
        for: 5m
        labels: {severity: warning}
        annotations: {summary: "Memori {{ $labels.instance }} > 90%"}

      - alert: ServiceFailed
        expr: node_systemd_unit_state{state="failed"} == 1
        for: 1m
        labels: {severity: critical}
        annotations: {summary: "Unit {{ $labels.name }} gagal di {{ $labels.instance }}"}

      - alert: BackupStale
        expr: time() - backup_last_success_timestamp_seconds > 26 * 3600
        labels: {severity: critical}
        annotations: {summary: "Backup {{ $labels.instance }} lebih dari 26 jam tidak sukses"}
```

```bash
promtool check config /etc/prometheus/prometheus.yml
promtool check rules /etc/prometheus/rules/infra.yml
sudo systemctl restart prometheus prometheus-alertmanager && sudo systemctl enable prometheus prometheus-alertmanager
```

Alertmanager: minimum, alert terlihat di UI Alertmanager/Prometheus (`/alerts`). **Bonus:** notifikasi Telegram (token bot disimpan di file di luar repo, memakai `bot_token_file`), sangat berguna karena tim tersebar dan tidak selalu menatap dashboard.

### Grafana

```bash
sudo apt install -y apt-transport-https gpg wget
wget -q -O - https://apt.grafana.com/gpg.key | gpg --dearmor | sudo tee /etc/apt/keyrings/grafana.gpg >/dev/null
echo "deb [signed-by=/etc/apt/keyrings/grafana.gpg] https://apt.grafana.com stable main" | sudo tee /etc/apt/sources.list.d/grafana.list
sudo apt update && sudo apt install -y grafana
sudo systemctl enable --now grafana-server
```

Ganti password admin saat login pertama (simpan di password manager). Datasource: `http://localhost:9090`. Bisa juga lewat file provisioning `/etc/grafana/provisioning/datasources/prometheus.yml` agar reproduksi mudah. Akses dari laptop anggota mana pun: `http://grafana.kel03.lab:3000`.

### Cara Memicu Alert (untuk uji dan demo)

| Alert | Cara memicu |
|---|---|
| InstanceDown | `sudo systemctl stop prometheus-node-exporter` di srv1 |
| CPUHigh | `sudo apt install stress-ng && stress-ng --cpu 2 --timeout 15m` |
| DiskUsageHigh | `fallocate -l <ukuran> /tmp/besar` (hapus setelah uji!) |
| ServiceFailed | Buat unit uji yang gagal (`systemd-run --unit=uji-gagal /bin/false`) |
| BackupStale | Hapus/ubah `backup.prom` (koordinasi A4) |

Untuk demo yang singkat, siapkan **rule demo** terpisah dengan `for: 30s` dan sebutkan terang-terangan bahwa itu versi cepat; rule produksi tetap pada nilai sebenarnya.

> `InstanceDown` juga akan menyala jika laptop host sebuah VM tidur atau ZeroTier terputus. Itu alert yang sah; catat penyebabnya di runbook dan jangan menyamakannya dengan kegagalan layanan.

### Opsional (nilai tambah)

- `prometheus-blackbox-exporter`: probe HTTPS portal (+ masa berlaku sertifikat) dan DNS.
- `prometheus-postgres-exporter` dengan role `pg_monitor` dari A4.

## Panduan Teknis — Automasi (Ansible)

Ansible adalah alat utama **promote** konfigurasi ke VM final. Control node bawaan: **srv3**. Alternatif: laptop anggota (Linux/macOS/WSL) lewat ZeroTier, dengan repo yang sama.

```bash
sudo apt install -y ansible shellcheck
```

Struktur `ansible/`:

```
ansible/
├── ansible.cfg
├── inventory.ini
└── playbooks/
    └── baseline.yml
```

`inventory.ini`:

```ini
[infra]
srv1.kel03.lab
[app]
srv2.kel03.lab
[ops]
srv3.kel03.lab
[all:vars]
ansible_user=adm-nama
ansible_ssh_private_key_file=~/.ssh/id_ed25519
```

`playbooks/baseline.yml` (idempoten):

```yaml
- name: Baseline semua server
  hosts: all
  become: true
  tasks:
    - name: Zona waktu Asia/Jakarta
      community.general.timezone:
        name: Asia/Jakarta

    - name: Paket dasar
      ansible.builtin.apt:
        name: [chrony, curl, vim, rsync, prometheus-node-exporter]
        state: present
        update_cache: true
        cache_valid_time: 3600

    - name: Argumen node_exporter (systemd + textfile)
      ansible.builtin.copy:
        dest: /etc/default/prometheus-node-exporter
        content: |
          ARGS="--collector.systemd --collector.textfile.directory=/var/lib/prometheus/node-exporter"
        mode: "0644"
      notify: Restart node_exporter

    - name: Direktori textfile collector
      ansible.builtin.file:
        path: /var/lib/prometheus/node-exporter
        state: directory
        mode: "0755"

    - name: Layanan aktif
      ansible.builtin.systemd:
        name: "{{ item }}"
        enabled: true
        state: started
      loop: [chrony, prometheus-node-exporter]

    - name: Sysctl hardening (dari A5)
      ansible.posix.sysctl:
        name: "{{ item.key }}"
        value: "{{ item.value }}"
        sysctl_file: /etc/sysctl.d/99-hardening.conf
        reload: true
      loop:
        - {key: net.ipv4.tcp_syncookies, value: "1"}
        - {key: net.ipv4.conf.all.accept_redirects, value: "0"}

  handlers:
    - name: Restart node_exporter
      ansible.builtin.systemd:
        name: prometheus-node-exporter
        state: restarted
```

```bash
cd ansible
ansible all -m ping
ansible-playbook playbooks/baseline.yml --syntax-check
ansible-playbook playbooks/baseline.yml --check --diff     # simulasi
ansible-playbook playbooks/baseline.yml -K                 # run 1: ada changed
ansible-playbook playbooks/baseline.yml -K                 # run 2: changed=0  <- BUKTI IDEMPOTEN
```

Catatan: paket `ansible` lengkap sudah menyertakan koleksi `community.general` dan `ansible.posix`; jika memakai `ansible-core` saja, instal koleksinya. Rahasia dengan `ansible-vault`; file password vault masuk `.gitignore`. Pakai `-K` (tanya password sudo) agar tidak perlu NOPASSWD. Koordinasi dengan A5 sebelum playbook mengubah SSH/UFW: ikuti **prosedur perubahan aman** di dokumennya (timer rollback), sebab Ansible bisa mengunci semua host sekaligus.

Kamu juga bertugas sebagai *code reviewer* semua skrip shell tim: wajib `set -euo pipefail` dan lulus `shellcheck` (`shellcheck backup.sh`).

## Yang Kamu Terima / Serahkan

| Dari/Ke | Isi |
|---|---|
| ◄ A1 | Otorisasi node + IP `.13`, DNS (dari A2) untuk nama target |
| ◄ A4 | Metrik `backup_last_success_timestamp_seconds` di textfile collector |
| ◄ A5 | Baseline hardening untuk playbook |
| ➜ A5 | Port: 3000 (Grafana, subnet), 9100 dari srv3, 9090/9093 localhost |
| ➜ A4 | Path backup srv3: `/etc/prometheus`, `/etc/alertmanager`, dashboard JSON; `/srv/backup` menampung backup tim |
| ➜ A1 | `monitoring.md`, tangkapan dashboard, hasil uji alert |

## Bukti untuk Demo & Dokumentasi

- Prometheus `/targets` semua UP; dashboard Grafana tampil di laptopmu atau laptop anggota lain.
- Alert dipicu live → muncul di `/alerts` atau Alertmanager (dan notifikasi bila bonus).
- Output Ansible run 1 dan run 2 (`changed=0`); `shellcheck` bersih.
- Tabel alert: nama, kondisi, arti, tindakan operator.

## Pertanyaan yang Mungkin Muncul

- Apa itu exporter? Mengapa Prometheus memakai model *pull*? Apa pengaruhnya saat target berada di jaringan ZeroTier?
- Jelaskan satu query PromQL kalian (mengapa `rate(...[5m])`?). Apa fungsi `for:` pada alert?
- Apa bedanya skrip shell dan Ansible? Apa arti **idempoten** dan bagaimana kalian membuktikannya?
- Bagaimana kalian memastikan backup tidak diam-diam gagal? (metrik `BackupStale`)
- Bagaimana membedakan `InstanceDown` karena layanan mati dengan karena laptop host offline?

## Jebakan Umum

- Target DOWN karena UFW belum mengizinkan `:9100` dari srv3 (koordinasi A5) atau karena nama DNS belum ter-resolve.
- `fstype` tidak difilter sehingga alert disk menyala untuk `tmpfs`/`overlay`.
- Path textfile collector berbeda dari yang diasumsikan → metrik backup tidak muncul.
- Playbook memakai `shell`/`command` tanpa `creates`/`changed_when` sehingga tidak idempoten.
- Menjalankan playbook yang mengubah firewall/SSH ke semua host tanpa timer rollback.
- Dashboard hanya ada di UI Grafana, tidak diekspor → hilang saat pemulihan.
