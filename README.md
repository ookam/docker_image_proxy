# docker_image_proxy

Cloudflare cache + [imgproxy](https://imgproxy.net/) を、Docker が入った VPS に置くだけで使うためのテンプレートです。

ConoHa VPS などの Ubuntu サーバーを想定しています。画像変換は公式 imgproxy Docker image をそのまま使い、Cloudflare 側で CDN キャッシュします。

## 構成

```text
Browser
  -> Cloudflare
    -> VPS:80
      -> Docker Compose
        -> ghcr.io/imgproxy/imgproxy
```

このリポジトリで管理するもの:

- `compose.yaml`: imgproxy の Docker Compose 定義
- `.env.example`: 許可する画像取得元ドメインや署名キーの設定例
- `scripts/deploy.sh`: ローカルから VPS へ配置して `docker compose up -d`
- `scripts/install-docker-ubuntu.sh`: Ubuntu VPS へ Docker Engine を入れる初回用スクリプト

## 最短手順

1. このリポジトリを fork します。
2. fork したリポジトリを clone します。

```bash
git clone git@github.com:your-name/docker_image_proxy.git
cd docker_image_proxy
```

3. ConoHa などで Ubuntu VPS を作成します。
4. GitHub Actions 用の SSH 鍵を作成します。

```bash
ssh-keygen -t ed25519 -N "" -f ~/.ssh/docker-image-proxy-deploy -C docker-image-proxy-deploy
```

5. 公開鍵を VPS に登録します。

```bash
ssh-copy-id -i ~/.ssh/docker-image-proxy-deploy.pub root@203.0.113.10
```

6. GitHub の `Settings` -> `Secrets and variables` -> `Actions` -> `Repository secrets` に必須 Secret を登録します。

```text
DEPLOY_HOST=203.0.113.10
DEPLOY_SSH_KEY=<~/.ssh/docker-image-proxy-deploy の中身>
IMGPROXY_ALLOWED_SOURCES=https://example.com/,https://images.example.net/
IMGPROXY_KEY=<openssl rand -hex 32 の値>
IMGPROXY_SALT=<openssl rand -hex 32 の値>
```

7. VPS に Docker がまだ無い場合は、GitHub の `Actions` タブから `Deploy` workflow を手動実行し、`Install Docker on the VPS before deploying` を有効にします。
8. 以後は `main` に push すると自動デプロイされます。

```bash
git push origin main
```

## 初期設定

```bash
cp .env.example .env
```

署名キーと salt を生成します。

```bash
openssl rand -hex 32
openssl rand -hex 32
```

`.env` を編集します。

```env
IMGPROXY_KEY=generated_hex_key
IMGPROXY_SALT=generated_hex_salt
IMGPROXY_ALLOWED_SOURCES=https://example.com/,https://images.example.net/
```

`IMGPROXY_ALLOWED_SOURCES` はカンマ区切りです。imgproxy 公式ドキュメントの注意どおり、ホスト指定の末尾には `/` を付けてください。

```env
# OK
IMGPROXY_ALLOWED_SOURCES=https://example.com/

# NG
IMGPROXY_ALLOWED_SOURCES=https://example.com
```

## ローカルで起動

```bash
docker compose up -d
docker compose logs -f imgproxy
```

デフォルトではホストの `0.0.0.0:80` をコンテナの `8080` に割り当てます。ローカルで 80 番を使いたくない場合は `.env` で変えます。

```env
IMGPROXY_PUBLIC_PORT=8080
```

## ConoHa / Ubuntu VPS へデプロイ

ConoHa で Ubuntu の VPS を作成し、サーバーの IP アドレスを控えます。

初回だけ Docker も一緒に入れる場合:

```bash
DEPLOY_HOST=203.0.113.10 \
DEPLOY_USER=root \
BOOTSTRAP_DOCKER=1 \
./scripts/deploy.sh
```

Docker 導入済みのサーバーへ通常デプロイする場合:

```bash
DEPLOY_HOST=203.0.113.10 \
DEPLOY_USER=root \
./scripts/deploy.sh
```

デプロイ先ディレクトリを変える場合:

```bash
DEPLOY_HOST=203.0.113.10 \
DEPLOY_PATH=/opt/image-proxy \
./scripts/deploy.sh
```

デプロイ後、VPS 上で次の状態になります。

```bash
cd /opt/docker_image_proxy
docker compose ps
```

## GitHub Actions で自動デプロイ

GitHub の `Settings` -> `Secrets and variables` -> `Actions` -> `Repository secrets` に以下を登録します。

必須:

| Secret | 例 | 役割 |
| --- | --- | --- |
| `DEPLOY_HOST` | `203.0.113.10` | VPS の IP またはホスト名 |
| `DEPLOY_SSH_KEY` | `-----BEGIN OPENSSH PRIVATE KEY-----...` | VPS に SSH 接続する秘密鍵 |
| `IMGPROXY_ALLOWED_SOURCES` | `https://example.com/,https://images.example.net/` | 画像取得を許可する URL prefix |
| `IMGPROXY_KEY` | `openssl rand -hex 32` の値 | 署名 URL 用 key |
| `IMGPROXY_SALT` | `openssl rand -hex 32` の値 | 署名 URL 用 salt |

任意:

| Secret | デフォルト | 役割 |
| --- | --- | --- |
| `DEPLOY_USER` | `root` | SSH ユーザー |
| `DEPLOY_PORT` | `22` | SSH ポート |
| `DEPLOY_PATH` | `/opt/docker_image_proxy` | VPS 上の配置先 |
| `DEPLOY_SSH_HOST_KEY` | 未設定時は `ssh-keyscan` | VPS の SSH host key を固定したい場合に設定 |
| `BOOTSTRAP_DOCKER` | `0` | `1` にすると deploy 時に Docker 導入も試みる |
| `IMGPROXY_VERSION` | `latest` | imgproxy Docker image tag |
| `IMGPROXY_PUBLIC_PORT` | `80` | VPS で公開するポート |
| `IMGPROXY_TTL` | `31536000` | `Cache-Control: max-age` 秒数 |
| `IMGPROXY_ALLOW_UNSAFE_URLS` | `false` | 署名なし URL を許可 |

`main` ブランチに push すると、自動で次を実行します。

```text
GitHub Actions
  -> Secrets から .env を生成
  -> SSH/rsync で VPS へ同期
  -> docker compose pull
  -> docker compose up -d --remove-orphans
```

初回だけ Docker 導入も Actions から行いたい場合は、`Actions` タブから `Deploy` workflow を手動実行し、`Install Docker on the VPS before deploying` を有効にしてください。もしくは `BOOTSTRAP_DOCKER=1` を Secret に入れておくと push 時にも Docker 導入を試みます。

SSH 鍵の作成例:

```bash
ssh-keygen -t ed25519 -N "" -f ~/.ssh/docker-image-proxy-deploy -C docker-image-proxy-deploy
```

公開鍵を VPS に登録します。

```bash
ssh-copy-id -i ~/.ssh/docker-image-proxy-deploy.pub root@203.0.113.10
```

秘密鍵 `~/.ssh/docker-image-proxy-deploy` の中身を `DEPLOY_SSH_KEY` に登録してください。

SSH host key を固定したい場合は、次の出力を `DEPLOY_SSH_HOST_KEY` に登録します。

```bash
ssh-keyscan -H 203.0.113.10
```

## Cloudflare 設定

1. Cloudflare に画像プロキシ用ドメインを追加します。例: `img.example.com`
2. DNS に `A` レコードを追加して VPS の IP に向け、Proxy status を Proxied にします。
3. ConoHa 側のセキュリティグループまたは firewall で TCP `80` を許可します。
4. このテンプレートの origin は HTTP `80` です。Cloudflare の SSL/TLS はまず `Flexible` で動作確認できます。
5. `Full` / `Full (strict)` にしたい場合は、VPS 側に Caddy や Nginx などの TLS 終端を追加してください。
6. Cache Rules で画像プロキシのホストをキャッシュ対象にします。

例:

```text
When incoming requests match:
  Hostname equals img.example.com

Then:
  Cache eligibility: Eligible for cache
  Edge TTL: Respect origin if available, or set a fixed TTL
```

imgproxy 側では `IMGPROXY_TTL` により `Cache-Control: max-age` が返ります。Cloudflare はこれを利用してキャッシュできます。

## URL 例

署名なしで試す場合は `.env` で一時的に次のようにします。

```env
IMGPROXY_ALLOW_UNSAFE_URLS=true
```

そのうえで:

```text
https://img.example.com/unsafe/resize:fit:600:400/plain/https://example.com/image.jpg
```

本番では `IMGPROXY_ALLOW_UNSAFE_URLS=false` のまま、署名付き URL をアプリ側で生成してください。

## よく使う環境変数

| 変数 | 役割 |
| --- | --- |
| `IMGPROXY_ALLOWED_SOURCES` | 画像取得を許可する URL prefix。カンマ区切り |
| `IMGPROXY_KEY` | 署名 URL 用の hex key |
| `IMGPROXY_SALT` | 署名 URL 用の hex salt |
| `IMGPROXY_TTL` | レスポンスの `Cache-Control: max-age` 秒数 |
| `IMGPROXY_USE_ETAG` | `ETag` を有効化 |
| `IMGPROXY_MAX_SRC_RESOLUTION` | 元画像の最大メガピクセル数 |
| `IMGPROXY_ALLOW_UNSAFE_URLS` | 署名なし URL を許可。開発用途のみ推奨 |
| `IMGPROXY_PUBLIC_PORT` | VPS で公開するポート |

## 運用メモ

更新:

```bash
./scripts/deploy.sh
```

サーバー側でログを見る:

```bash
cd /opt/docker_image_proxy
docker compose logs -f imgproxy
```

停止:

```bash
cd /opt/docker_image_proxy
docker compose down
```

imgproxy の公式 Docker image は `ghcr.io/imgproxy/imgproxy` です。設定項目は公式ドキュメントの [configuration options](https://docs.imgproxy.net/configuration/options) を参照してください。
