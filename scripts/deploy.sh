#!/usr/bin/env bash
set -euo pipefail

DEPLOY_HOST="${DEPLOY_HOST:?Set DEPLOY_HOST to your VPS IP or hostname}"
DEPLOY_USER="${DEPLOY_USER:-root}"
DEPLOY_PORT="${DEPLOY_PORT:-22}"
DEPLOY_PATH="${DEPLOY_PATH:-/opt/docker_image_proxy}"
BOOTSTRAP_DOCKER="${BOOTSTRAP_DOCKER:-0}"

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(cd -- "${SCRIPT_DIR}/.." && pwd)"
SSH_TARGET="${DEPLOY_USER}@${DEPLOY_HOST}"
SSH_OPTS=(-p "${DEPLOY_PORT}")

if ! command -v rsync >/dev/null 2>&1; then
  echo "rsync is required on the deploy machine." >&2
  exit 1
fi

if [[ ! -f "${PROJECT_DIR}/.env" ]]; then
  echo "Missing ${PROJECT_DIR}/.env. Copy .env.example to .env and edit it first." >&2
  exit 1
fi

echo "Deploying to ${SSH_TARGET}:${DEPLOY_PATH}"

ssh "${SSH_OPTS[@]}" "${SSH_TARGET}" "mkdir -p '${DEPLOY_PATH}'"

if [[ "${BOOTSTRAP_DOCKER}" == "1" ]]; then
  echo "Ensuring rsync exists on the remote host..."
  ssh "${SSH_OPTS[@]}" "${SSH_TARGET}" "if ! command -v rsync >/dev/null 2>&1; then apt-get update && apt-get install -y rsync; fi"
fi

rsync -az --delete \
  -e "ssh -p ${DEPLOY_PORT}" \
  --exclude ".git/" \
  --exclude ".DS_Store" \
  --exclude "/github-actions-deploy*" \
  --exclude "/id_*" \
  --exclude "/*.pem" \
  "${PROJECT_DIR}/" \
  "${SSH_TARGET}:${DEPLOY_PATH}/"

if [[ "${BOOTSTRAP_DOCKER}" == "1" ]]; then
  echo "Installing Docker on the remote host if needed..."
  ssh "${SSH_OPTS[@]}" "${SSH_TARGET}" "bash '${DEPLOY_PATH}/scripts/install-docker-ubuntu.sh'"
fi

echo "Starting imgproxy..."
ssh "${SSH_OPTS[@]}" "${SSH_TARGET}" "cd '${DEPLOY_PATH}' && docker compose pull && docker compose up -d --remove-orphans && docker compose ps"

echo "Done."
