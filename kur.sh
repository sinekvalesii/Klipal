#!/usr/bin/env bash
# Klipal sunucu kurulumu: Ubuntu (Oracle Cloud Always Free, ARM veya AMD).
# Kullanım (sunucu oluştururken "cloud-init script" kutusuna ya da sunucuda root olarak):
#   curl -fsSL https://raw.githubusercontent.com/sinekvalesii/Klipal/main/kur.sh | bash
# Yapım: selcukyus
set -euxo pipefail
export DEBIAN_FRONTEND=noninteractive

ORIGINS="${ALLOWED_ORIGINS:-https://sinekvalesii.github.io}"

# 1) Docker ve gerekli araçlar
apt-get update
apt-get install -y docker.io git curl gpg debian-keyring debian-archive-keyring apt-transport-https netfilter-persistent
systemctl enable --now docker

# 2) Klipal'ı indir, kur ve çalıştır. Güncelleme betiği her pazartesi gece de çalışır (yt-dlp güncel kalsın).
cat > /usr/local/bin/klipal-guncelle <<EOF
#!/usr/bin/env bash
set -e
rm -rf /opt/klipal
git clone --depth 1 https://github.com/sinekvalesii/Klipal /opt/klipal
docker build --pull --no-cache -t klipal /opt/klipal
docker rm -f klipal 2>/dev/null || true
docker run -d --name klipal --restart unless-stopped -p 127.0.0.1:8000:8000 \\
  -e ALLOWED_ORIGINS="$ORIGINS" -e TRUST_PROXY=1 -e MAX_CONCURRENT=2 -e MAX_FILE_MB=1024 klipal
docker image prune -f
EOF
chmod +x /usr/local/bin/klipal-guncelle
/usr/local/bin/klipal-guncelle
echo "0 4 * * 1 root /usr/local/bin/klipal-guncelle >> /var/log/klipal-guncelle.log 2>&1" > /etc/cron.d/klipal

# 3) Ücretsiz alan adı (IP-adresi.sslip.io) ve otomatik https (Caddy)
curl -1sLf https://dl.cloudsmith.io/public/caddy/stable/gpg.key | gpg --batch --yes --dearmor -o /usr/share/keyrings/caddy-stable-archive-keyring.gpg
curl -1sLf https://dl.cloudsmith.io/public/caddy/stable/debian.deb.txt > /etc/apt/sources.list.d/caddy-stable.list
apt-get update
apt-get install -y caddy
IP="$(curl -fsS https://api.ipify.org)"
HOST="${IP//./-}.sslip.io"
cat > /etc/caddy/Caddyfile <<EOF
$HOST {
  reverse_proxy 127.0.0.1:8000 {
    flush_interval -1
  }
}
EOF
systemctl restart caddy

# 4) Oracle Ubuntu imajındaki güvenlik duvarında 80 ve 443'ü aç
R=(-m state --state NEW -p tcp --dport 80 -j ACCEPT); iptables -C INPUT "${R[@]}" 2>/dev/null || iptables -I INPUT 6 "${R[@]}"
R=(-m state --state NEW -p tcp --dport 443 -j ACCEPT); iptables -C INPUT "${R[@]}" 2>/dev/null || iptables -I INPUT 6 "${R[@]}"
netfilter-persistent save || true

echo "https://$HOST" > /root/klipal-adres.txt
echo "Klipal hazır: https://$HOST"
